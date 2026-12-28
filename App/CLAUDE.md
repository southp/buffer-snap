# App (SwiftUI views)

Notes for working on the app's views. Repo-wide rules are in the root `CLAUDE.md`.

## Views

Views live in `App/Views/`. `BufferSnapApp` is the composition root: it builds `AppEnvironment` and owns `AppModel`
(`@State`), and passes both to `RootView`, which shows the capture list, or the camera while Snap an Idea has it open.

- **A screen is a container; a view is stateless.** A `…Screen` (e.g. `CaptureListScreen`) owns its Core model in
  `@State`, loads it (`.task`) and forwards actions to it. It renders through a `…View` that takes plain values plus
  closures (`CaptureListView(captures:now:onDelete:)`), so a snapshot test can show any state without async loading.
  A view with no state of its own (`SignInPromptRow`) is just the view, with its action as a closure.
- **No logic in views.** Routing, loading, deleting and every other state change belong to a Core model and its unit
  tests. A view may only map values to pixels (a kind's SF Symbol, a status's color).
- **Draw with the Paper & Ink theme** (`Shared/Theme.swift`, `Shared/ThemeStyles.swift`): `Theme`'s colors, the
  `.inter(_:)` font and the `.caveat(_:)` view modifier, `.cardRow(_:)` for a list row in a card, `PaperInkButtonStyle`,
  `Pill` and `Badge`. Never a hard-coded color or the system font. A screen is a grouped `List` with
  `.paperInkScreen(title:)` and a `ScreenTitle` row (`docs/decisions/84-paper-and-ink.md`).
  - **Caveat draws past its frame.** Its handwritten letters reach past their own width, and SwiftUI clips a `Text`
    at its frame, which cut off the last "s" of "Captures" (#97). Set Caveat only with `ScreenTitle` or
    `.caveat(_:)`, which give it room to draw (`docs/decisions/97-caveat-draws-past-its-frame.md`), and never clip
    its frame (`.clipped()`, a clip shape, `.drawingGroup()`).
- **The toolbar's `person` chip opens one menu**, `AccountMenuItems`, in sections. Add an item to the section it
  belongs in, never a second menu:
  1. The account header: who is signed in (#92).
  2. Settings and guides: Batching, then Appearance (System, Light or Dark, #144), then How to Capture, the
     guide to all three ways (#98, #166).
  3. Help: Report a Problem (the support page's `#report`, never GitHub directly: most users have no GitHub account)
     and Source Code on GitHub.
  4. Sign Out, only while signed in.
  5. The version and build ("BufSnap 1.1 (42)"), not tappable, so people can quote it in a report.

  The screen passes the URLs (`ProjectLinks`) and the version (`AppVersion`, read from `Bundle.main`); the view builds
  neither.
- **Never read the clock or the locale in a view.** Take `now: Date` as a parameter (the screen feeds it from a
  `TimelineView`), and read `locale`/`calendar` from the environment. That's what keeps snapshots identical on every
  machine and every day. Snapshot tests count from `Capture.samplesReferenceDate`, the date `Capture.samples()` is
  dated against.

## Texts

Every text someone reads or hears is in one String Catalog, `Shared/Localizable.xcstrings`, for the app, the widget, the
share extension and Core (`docs/decisions/100-one-string-catalog.md`).

- **Write the English text in the code**, as `Text("…")` or a `LocalizedStringResource`, never as a `String`. For a text
  that isn't ours, such as the words of an idea, use `Text(verbatim:)`.
- **Then run `just strings`** and commit the catalog. `just test` fails while the two differ.
- **Where a `String` is needed**, use `LocalizedStringResource.text(in: locale)` with the environment's locale.
- **Never assign `? :` to an optional `LocalizedStringResource`:** the compiler leaves its second text out of the catalog.
- **Then translate it** to Traditional Chinese (`zh-Hant`) in the catalog, with `"state" : "translated"`. `just lint`
  fails on a text without one. Name iOS's own buttons as iOS does in Chinese, such as 加入控制項目 for Add a Control.
  A bold part can't end in full-width punctuation: Markdown then shows the `**`, so put the colon after it.
- **An idea is 靈感** in Chinese, as in Buffer's own app, counted with 則: never 點子. Leave the noun out or say 內容 where
  it's awkward (`docs/decisions/104-idea-in-chinese.md`).
- **Look at it in Chinese:** pass `locale: .traditionalChinese` to `assertScreenSnapshot`.
- **The permission prompts** are in `App/target.yml` and, in every language, in `App/InfoPlist.xcstrings`. Change both.

## The camera

Snap an Idea's control and its widget, on the Home Screen and on the Lock Screen, are the only ways to the camera: never
add a button for it in the app (`docs/decisions/165-camera-from-the-control.md`,
`docs/decisions/187-snap-home-screen-widget.md`, `docs/decisions/191-snap-lock-screen-widget.md`).
`SnapIdeaModel.session` says whether it's open.

- **Two ways in, both to `SnapIdeaModel.open()`:** `SnapIdeaIntent.onRun`, which the control and the widgets run, and
  `SnapWidgetActivity`, for a Lock Screen tap that only opens the app with an `NSUserActivity` naming the widget's kind
  (`BufferSnapApp`'s `onContinueUserActivity`). Keep both: on an iPhone the camera opened first from the Lock Screen,
  but which one fired wasn't recorded. Never open it from a URL, which any other app could open too.

- **Every picture and clip goes through `environment.mediaInbox`**, in `SnapIdeaSession`. Never keep one in memory as if
  it were saved (`docs/decisions/165-camera-session.md`).
- **A tap takes a picture, a hold records a clip** (`docs/decisions/190-record-clips-in-snap.md`). The shutter only
  forwards its touch, down, up or taken away, through `SnapShutterActions`; `SnapIdeaSession` decides what it was. Keep
  a picture on the finger coming up, with no wait, and the shutter red only while it records.
- **The microphone is the session's only while a clip records.** `ClipRecorder` adds it for a clip with sound and
  removes it after. Set up or turn off the audio session only through `AppAudioSession`, which dictation shares: never
  let the capture session configure it, or a clip would end a dictation that's running.
- **Keep `coveredOffScreen()`**, or iOS starts the camera with a picture of the list. It shows the same as the launch
  screen in `App/Info.plist`, so change both (`docs/decisions/165-doodle-bulb-off-screen.md`).
- **Nothing may come up over it,** such as an alert or a permission prompt. Make it wait until `snapIdea.session` is
  `nil`, as `RootView`'s alerts do.
- **The simulator has no camera**, so a Debug build draws one (`App/Camera/MockCameraScene.swift`). It works with the
  control, and `-snapIdea YES` opens it at launch. Add `-mockCamera refused` to see it refused:
  `xcrun simctl launch "$(just _sim-udid)" me.southp.buffersnap -mockAuth signedIn -snapIdea YES`
- **`AppleCamera` only runs on an iPhone** (`just device`). Check a change to it there: the first frame, a close-up,
  the flash, both sides, a picture held sideways, and a video call that takes the camera. For clips: a tap still takes a
  picture at once, a clip has sound and plays the right way up, it stops at a minute, and locking the iPhone or a call
  mid-clip keeps what was recorded.
- **On the simulator, a hold needs a touch that stays down:** `axe touch -x <x> -y <y> --down`, then `--up` later. The
  drawn camera records a real movie of its scene, so the strip and the list show a clip with its length.

## UI loop

You can see the UI without the Xcode GUI in two ways: snapshot tests for one view in one state, and XcodeBuildMCP
for the whole running app.

### One view: snapshot tests (the playground)

Each view gets a snapshot test in `AppTests/` that renders it, full-screen, in each state that matters. The loop:

1. Change the view.
2. `just snapshots-record` renders every snapshot to `AppTests/__Snapshots__/<test file>/<test>.<name>.png`.
3. Read the PNG (the Read tool shows images). Compare it with what you meant to build.
4. Iterate until it looks right, then commit the PNGs with the code.

- Write snapshot tests with `assertScreenSnapshot(of:named:)` from `AppTests/Support/Snapshot.swift`. It owns the
  device (iPhone 16, the pinned `SIM_DEVICE`), light mode, the en_US locale with a Gregorian calendar in GMT, and
  the 0.98 perceptual precision. Don't pass your own. For a dark variant of a main state, pass `appearance: .dark` and
  name it after the light one with `-dark` (`named: "fiveSamples-dark"`).
- Snapshot a screen's stateless view, not the screen. Wrap it in a `NavigationStack` if the screen shows it in one,
  so its title renders.
- Name each snapshot after the state it shows (`named: "empty"`, `named: "signedOut"`), one PNG per state.
- Keep truncated text out of snapshot fixtures: a truncated line can render 1px off on CI and fail a snapshot that
  passes locally (`docs/decisions/27-no-truncated-text-in-snapshots.md`). Don't lower the precision to absorb it.
- `just test` never records. A view that renders differently fails, and the failure names two PNGs: the reference
  in `AppTests/__Snapshots__/` and the new rendering in `build/snapshot-failures/`. Read both.
- **Never re-record just to make a failing test pass.** Look at the diff first. Re-record only when the change is
  the one you intended, and list each re-recorded PNG and why in the PR's "Snapshot changes".
- **A snapshot can bake a rendering bug into its reference.** Then the test passes on the bug: the clipped "Captures"
  title was the reference image until #97. Read each new reference PNG closely, at full size, edges included, before
  committing it.

### Whole app: XcodeBuildMCP

For multi-screen flows (navigation, sign-in, anything a single view can't show), use the XcodeBuildMCP tools that
`.mcp.json` registers: build and run, tap, swipe, type, and screenshot the app in the Simulator.

- **Use this worktree's simulator**, never a shared one: get its UDID with `just _sim-udid`, then call
  `session_set_defaults` with `simulatorId` set to it, `projectPath` set to this worktree's `BufferSnap.xcodeproj`,
  `scheme: "BufferSnap"` and `derivedDataPath` set to this worktree's `build/DerivedData`.
- Run `just gen` first: the Xcode project is generated, so it may not exist yet.
- Don't pass `persist: true`. It writes the machine-local UDID to `.xcodebuildmcp/config.yaml` in the repo.
- Typical flow: `build_run_sim` → `snapshot_ui` (find tap targets) → `tap` → `screenshot`.
- If a tap reports success but nothing happens, use a physical touch. The `tap` tool drives AXe with a simulated tap,
  which SwiftUI buttons and swipe actions ignored on the iOS 27.2 simulator (#3), and it can't change the style. Run
  the AXe binary bundled with XcodeBuildMCP instead (find it with
  `find ~/.npm/_npx -path '*xcodebuildmcp/bundled/axe' -type f`):
  `axe tap -x <x> -y <y> --tap-style physical --udid "$(just _sim-udid)"`. Its `axe swipe` worked as is.
- Screenshots from a run don't replace snapshot tests. Once a screen looks right, cover its states with snapshots.

## The capture file

Only the app reads and writes captures, in one file.

- **The file:** `captures-v2.json` in the App Group container `group.me.southp.buffersnap`. Get its URL from
  `SharedStorage.capturesFileURL()`; never build the path yourself.
- **The store:** `JSONFileCaptureStore`, wrapped in `CappedCaptureStore`, built once in `BufferSnapApp`. `AppEnvironment`
  wraps that in `MediaCleaningCaptureStore`, which deletes the pictures and videos no capture needs any more. Read and
  write only through `environment.captureStore`: past it, the clean-up misses files, and
  `docs/decisions/46-no-file-coordination.md` relies on there being a single writer.
- **The files behind it:** `environment.mediaStore` keeps pictures and videos in the app's own
  `Application Support/CaptureMedia/`, not in the App Group (`docs/decisions/159-media-files.md`).
- **New pictures and videos** wait in `MediaInbox/` in the App Group container, from `SharedStorage.mediaInboxURL()`.
  Never make a capture of one yourself: `environment.takeInMedia()` does, exactly once
  (`docs/decisions/171-media-inbox.md`).
- **A missing file means no captures.** Nothing seeds it.
- **The mock captures are removed at launch.** The buttons that wrote them are gone, and the app deletes what they left
  (`docs/decisions/41-remove-mock-captures-by-text.md`).

Inspect it on the simulator:

```sh
UDID="$(just _sim-udid)"
cat "$(xcrun simctl get_app_container "$UDID" me.southp.buffersnap group.me.southp.buffersnap)/captures-v2.json"
```

## App icon

`App/Assets.xcassets/AppIcon.appiconset/` holds three 1024×1024 PNGs with no transparency, generated from
`docs/design/app-icon.svg`: the light icon and iOS 18's dark and tinted ones. The SVG's drawing is the light icon, and
its own style recolors it for the other two. Edit the SVG, run `just app-icon`, and commit all four files
(`docs/decisions/84-doodle-bulb-icon.md`). Then run `just splash-bulb`: the launch screen's `DoodleBulb.imageset` is the
same bulb without its background.
