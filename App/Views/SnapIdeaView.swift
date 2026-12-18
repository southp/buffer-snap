import BufferSnapCore
import SwiftUI

/// Paper & Ink around a plain viewfinder: the pictures taken so far under it, and everything to tap at the bottom,
/// within reach of one thumb (`docs/decisions/165-camera-screen.md`).
struct SnapIdeaView<Viewfinder: View>: View {
    let camera: SnapIdeaCameraState
    let shots: [SnapIdeaSession.Shot]
    let notice: SnapIdeaSession.Notice?
    let isFull: Bool
    /// After Done, while the last pictures are being saved.
    let isEnding: Bool
    let flash: CameraFlash
    let position: CameraPosition
    let canTakePicture: Bool
    let canTurnCamera: Bool
    let onTakePicture: () -> Void
    let onRemove: (SnapIdeaSession.Shot.ID) -> Void
    let onChangeFlash: () -> Void
    let onTurnCamera: () -> Void
    let onDone: () -> Void
    @ViewBuilder let viewfinder: Viewfinder

    var body: some View {
        VStack(spacing: 12) {
            SnapViewfinder(camera: camera, shotCount: shots.count) {
                viewfinder
            }
            .frame(maxHeight: .infinity)
            if camera.isUsable || !shots.isEmpty {
                message
                SnapShotStrip(shots: shots, isEnabled: !isEnding, onRemove: onRemove)
            }
            controls
        }
        .padding(.horizontal, Theme.cardMargin)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper)
        .onChange(of: notice) { _, notice in
            if let notice {
                AccessibilityNotification.Announcement(String(localized: notice.message)).post()
            }
        }
        .onChange(of: savedCount) { old, new in
            if new > old {
                AccessibilityNotification.Announcement(String(localized: "Picture \(new) saved")).post()
            }
        }
    }

    private var savedCount: Int {
        shots.count { $0.state != .saving }
    }

    /// What went wrong, what it's waiting for, or that it's full, or else what becomes of the pictures.
    private var message: some View {
        Group {
            if let notice {
                Text(notice.message)
                    .foregroundStyle(Theme.tomatoText)
            } else if isEnding {
                Text("Saving your pictures…")
                    .foregroundStyle(Theme.muted)
            } else if isFull {
                Text("That's \(shots.count) pictures, the most one idea holds.")
                    .foregroundStyle(Theme.ink)
            } else if shots.isEmpty {
                Text("The pictures you take become one idea.")
                    .foregroundStyle(Theme.muted)
            } else {
                Text("Tap a picture to remove it.")
                    .foregroundStyle(Theme.muted)
            }
        }
        .font(.inter(.subheadline, weight: .semibold))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Without a camera there's only Done.
    private var controls: some View {
        HStack(spacing: 8) {
            if camera.isUsable {
                HStack(spacing: 10) {
                    SnapFlashButton(flash: flash, onChange: onChangeFlash)
                        .disabled(!camera.hasFlash || isEnding)
                    SnapTurnCameraButton(position: position, onTurn: onTurnCamera)
                        .disabled(!canTurnCamera)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                SnapShutterButton(onTakePicture: onTakePicture)
                    .disabled(!canTakePicture)
            }
            Button(isEnding ? "Saving…" : "Done", action: onDone)
                .buttonStyle(.paperInkChip)
                .fixedSize()
                .disabled(isEnding)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        // Like a toolbar's, these stop growing before they'd no longer fit next to each other.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// What there is to show of the camera.
enum SnapIdeaCameraState: Equatable {
    /// Turning on, or waiting for the answer to iOS's question.
    case starting
    case ready(hasFlash: Bool)
    case interrupted
    case unavailable
    /// `canOpenSettings` is false if there's no switch there that the user can turn on.
    case notAllowed(canOpenSettings: Bool)

    init(permission: CameraPermission?, status: CameraStatus) {
        switch (permission, status) {
        case (.denied, _):
            self = .notAllowed(canOpenSettings: true)
        case (.restricted, _):
            self = .notAllowed(canOpenSettings: false)
        case (.granted, .ready(let hasFlash)):
            self = .ready(hasFlash: hasFlash)
        case (.granted, .interrupted):
            self = .interrupted
        case (.granted, .unavailable):
            self = .unavailable
        case (.granted, .starting), (.undetermined, _), (nil, _):
            self = .starting
        }
    }

    var hasFlash: Bool {
        self == .ready(hasFlash: true)
    }

    /// Whether there are, or will be, pictures to take.
    var isUsable: Bool {
        switch self {
        case .starting, .ready, .interrupted:
            true
        case .unavailable, .notAllowed:
            false
        }
    }
}

extension SnapIdeaSession.Notice {
    fileprivate var message: LocalizedStringResource {
        switch self {
        case .notTaken:
            "The camera didn't take that picture. Try again."
        case .clipNotRecorded:
            "The camera didn't record that clip. Try again."
        case .clipNotSaved:
            "Couldn't save that clip. Your iPhone may be full."
        case .noSound:
            "Recording without sound, as the microphone is off for BufSnap. You can turn it on in Settings."
        case .notSaved:
            "Couldn't save that picture. Your iPhone may be full."
        case .notRemoved:
            "Couldn't remove that picture. Try again."
        case .notFinished:
            "Your pictures are safe, but couldn't become an idea yet. Your iPhone may be full. Try Done again."
        }
    }
}
