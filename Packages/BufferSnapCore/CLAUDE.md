# BufferSnapCore

The app's logic: models, services and view models. Layers and data flow: [`docs/architecture.md`](../../docs/architecture.md).

## Rules

- **Logic lives here, so views stay thin.** State, actions, routing and persistence go in Core, where
  `just test-core` covers them. A SwiftUI view only renders a model and forwards taps to its actions.
- **No UI imports.** Never import SwiftUI, SwiftUICore, UIKit, AppKit or WidgetKit here, tests included.
  `just lint` fails on it (`no_ui_import_in_core` in `.swiftlint.yml`); don't work around it.
- **A new service starts as a protocol plus a mock.** Make the protocol `Sendable` with `async throws` methods,
  ship an in-memory or mock implementation next to it (an `actor` if it holds state), and add it to
  `AppEnvironment`. The real implementation comes later and only `BufferSnapApp` picks it.
- **View models are `@Observable @MainActor final class`es** under `Features/`. They take services through `init`
  and never build them. Expose state as `public private(set) var`; change it only through actions.

- **What the share extension needs goes in `BufferSnapInbox`,** a module of its own that BufferSnapCore builds on and
  exports, so `import BufferSnapCore` brings it along. Keep it free of anything that signs in, talks to Buffer or touches
  the captures: a module comes along whole in every binary that links it
  (`docs/decisions/164-the-extension-links-only-the-inbox.md`). What only Core uses of it is `package`, not `public`.

## Layout

| Folder | Holds |
|---|---|
| `Sources/BufferSnapInbox/` | The inbox for new pictures and videos, where it is in the App Group, and in `Share/` the rules of a share |
| `Sources/BufferSnapCore/Models/` | Plain `Sendable` value types (`Capture`) |
| `Sources/BufferSnapCore/Services/` | Service protocols, their mocks, and `AppEnvironment` |
| `Sources/BufferSnapCore/Features/` | View models (`AppModel`, `CaptureListModel`) |
| `Tests/BufferSnapCoreTests/` | Swift Testing tests; test-only fakes go in `TestDoubles.swift` |

## Testing

- `just test-core` runs `swift test` on macOS: no simulator, no Xcode project. `just test` runs it too.
- Test public behavior through `import BufferSnapCore` (not `@testable`), and test models against
  `InMemoryCaptureStore` / `MockAuthService`, or a failing fake from `TestDoubles.swift` for error paths.
- Mark suites that use view models `@MainActor`.
- Never wait in a blocking call inside an `async` test, such as `AVAssetReader`'s `copyNextSampleBuffer()`. Async tests
  share as many threads as the machine has cores, three on CI, so a few of them waiting can stop every test for good.
  Give the call a thread of its own, like `VideoReading` does.
- `just test-core` stops the tests after 5 minutes and prints what each thread is waiting for. Look there for a hang.
