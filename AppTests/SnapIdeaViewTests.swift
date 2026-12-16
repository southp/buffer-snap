import BufferSnapCore
import SwiftUI
import Testing
import UIKit

@testable import BufferSnap

/// The camera screen, rendered full-screen to AppTests/__Snapshots__/SnapIdeaViewTests/, with a drawn scene where the
/// iPhone shows what its camera sees.
@MainActor
struct SnapIdeaViewTests {
    @Test func ready() {
        assertScreenSnapshot(of: screen(), named: "ready")
    }

    @Test func readyDark() {
        assertScreenSnapshot(of: screen(), named: "ready-dark", appearance: .dark)
    }

    /// The last one is still being saved, so it doesn't show a picture yet.
    @Test func pictures() {
        assertScreenSnapshot(of: screen(shots: Self.saved(3) + [.init(id: 4, state: .saving)]), named: "pictures")
    }

    @Test func picturesDark() {
        assertScreenSnapshot(
            of: screen(shots: Self.saved(3) + [.init(id: 4, state: .saving)]), named: "pictures-dark",
            appearance: .dark)
    }

    /// The newest is in view, and the shutter is off.
    @Test func full() {
        assertScreenSnapshot(of: screen(shots: Self.saved(10), isFull: true), named: "full")
    }

    /// With the front camera and no flash to use.
    @Test func front() {
        assertScreenSnapshot(
            of: screen(camera: .ready(hasFlash: false), shots: Self.saved(1), flash: .never, position: .front),
            named: "front")
    }

    @Test func ending() {
        assertScreenSnapshot(
            of: screen(shots: Self.saved(2) + [.init(id: 3, state: .saving)], isEnding: true), named: "ending")
    }

    @Test(arguments: [
        (SnapIdeaSession.Notice.notTaken, "notTaken"), (.notSaved, "notSaved"), (.notRemoved, "notRemoved"),
        (.notFinished, "notFinished"),
    ])
    func notices(notice: SnapIdeaSession.Notice, name: String) {
        assertScreenSnapshot(of: screen(shots: Self.saved(2), notice: notice), named: name)
    }

    @Test func interrupted() {
        assertScreenSnapshot(of: screen(camera: .interrupted, shots: Self.saved(2)), named: "interrupted")
    }

    /// The pictures taken before it failed are still there.
    @Test func unavailable() {
        assertScreenSnapshot(of: screen(camera: .unavailable, shots: Self.saved(2)), named: "unavailable")
    }

    @Test func refused() {
        assertScreenSnapshot(of: screen(camera: .notAllowed(canOpenSettings: true)), named: "refused")
    }

    @Test func refusedDark() {
        assertScreenSnapshot(
            of: screen(camera: .notAllowed(canOpenSettings: true)), named: "refused-dark", appearance: .dark)
    }

    /// Nothing in Settings changes it, so there's no button to go there.
    @Test func restricted() {
        assertScreenSnapshot(of: screen(camera: .notAllowed(canOpenSettings: false)), named: "restricted")
    }

    @Test func largeText() {
        assertScreenSnapshot(
            of: screen(shots: Self.saved(3), notice: .notFinished).dynamicTypeSize(.accessibility3),
            named: "largeText")
    }

    @Test func refusedLargeText() {
        assertScreenSnapshot(
            of: screen(camera: .notAllowed(canOpenSettings: true)).dynamicTypeSize(.accessibility3),
            named: "refusedLargeText")
    }

    /// iOS ends an app that turns the camera on without saying why it needs it.
    @Test func theAppSaysWhyItNeedsTheCamera() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") is String)
    }

    // MARK: What's shown for each answer and status

    @Test(arguments: [
        (nil, CameraStatus.starting, SnapIdeaCameraState.starting),
        (CameraPermission.undetermined, .starting, .starting),
        (.granted, .starting, .starting),
        (.granted, .ready(hasFlash: true), .ready(hasFlash: true)),
        (.granted, .interrupted, .interrupted),
        (.granted, .unavailable, .unavailable),
        (.denied, .starting, .notAllowed(canOpenSettings: true)),
        (.restricted, .starting, .notAllowed(canOpenSettings: false)),
    ])
    func cameraState(permission: CameraPermission?, status: CameraStatus, expected: SnapIdeaCameraState) {
        #expect(SnapIdeaCameraState(permission: permission, status: status) == expected)
    }

    // MARK: Fixtures

    private func screen(
        camera: SnapIdeaCameraState = .ready(hasFlash: true),
        shots: [SnapIdeaSession.Shot] = [],
        notice: SnapIdeaSession.Notice? = nil,
        isFull: Bool = false,
        isEnding: Bool = false,
        flash: CameraFlash = .auto,
        position: CameraPosition = .back
    ) -> some View {
        let isReady = camera == .ready(hasFlash: true) || camera == .ready(hasFlash: false)
        return SnapIdeaView(
            camera: camera,
            shots: shots,
            notice: notice,
            isFull: isFull,
            isEnding: isEnding,
            flash: flash,
            position: position,
            canTakePicture: isReady && !isFull && !isEnding,
            canTurnCamera: isReady && !isEnding,
            onTakePicture: {},
            onRemove: { _ in },
            onChangeFlash: {},
            onTurnCamera: {},
            onDone: {},
            viewfinder: {
                Canvas { context, size in
                    context.withCGContext {
                        MockCameraScene.draw(in: $0, size: size, at: Self.date(6), position: position)
                    }
                }
            }
        )
    }

    private static func saved(_ count: Int) -> [SnapIdeaSession.Shot] {
        (1...count).map { number in
            let size = CGSize(width: 240, height: 320)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let picture = UIGraphicsImageRenderer(size: size, format: format).pngData {
                MockCameraScene.draw(in: $0.cgContext, size: size, at: date(Double(number) + 1), position: .back)
            }
            return SnapIdeaSession.Shot(id: number, state: .saved(thumbnail: picture))
        }
    }

    /// The sun's place depends only on this.
    private static func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }
}
