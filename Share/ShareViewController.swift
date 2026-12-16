import BufferSnapInbox
import SwiftUI
import UIKit

/// The share extension: saves what's shared to the inbox, says so, and closes. What becomes of it is up to the app
/// (`docs/decisions/164-the-extension-never-sends.md`).
final class ShareViewController: UIViewController {
    private lazy var session = makeSession()

    override func viewDidLoad() {
        super.viewDidLoad()
        // Swiping the sheet down looks like closing something that's done. Until it is, there's Cancel.
        isModalInPresentation = true
        show(ShareScreen(session: session) { [weak self] in self?.close() })
        Task {
            await save()
        }
    }

    /// Swiped down, rather than closed.
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        askForWakeUp()
    }

    private func save() async {
        let time = TimeToFinish()
        await session.run()
        isModalInPresentation = false
        askForWakeUp()
        time.end()
        switch session.phase {
        case .saved:
            try? await Task.sleep(for: .seconds(secondsToRead))
            close()
        case .cancelled:
            close()
        case .saving, .savedSome, .notSaved:
            // Something needs reading, so it stays until it's closed.
            break
        }
    }

    private var secondsToRead: Double {
        let isLong = session.leavesSomethingOut || UIAccessibility.isVoiceOverRunning
        return isLong ? 3 : 1.2
    }

    private func close() {
        askForWakeUp()
        extensionContext?.completeRequest(returningItems: nil)
    }

    /// Also when the sheet is gone, as someone may have read it for longer than the first one waits.
    private func askForWakeUp() {
        if session.phase.hasSaved {
            ShareWakeUp.ask()
        }
    }

    private func makeSession() -> ShareSession {
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let contents = SharedContents(items.flatMap { $0.attachments ?? [] }) { object in
            guard let image = object as? UIImage else {
                return nil
            }
            // A PNG loses nothing, but can't say which way up it is.
            return image.imageOrientation == .up ? image.pngData() : image.jpegData(compressionQuality: 0.95)
        }
        return ShareSession(
            items: contents.items,
            leavesSomethingOut: contents.leavesSomethingOut,
            inbox: { FileMediaInbox(directory: try SharedStorage.mediaInboxURL()) }
        )
    }

    private func show(_ screen: ShareScreen) {
        let host = UIHostingController(rootView: screen)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)
    }
}

/// Asks iOS not to stop the extension while files are being saved, in case someone leaves the other app right away.
/// If iOS does stop it, the files that are whole are taken in later.
private struct TimeToFinish {
    private let isDone = DispatchSemaphore(value: 0)

    init() {
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Save what's shared") { [isDone] isExpired in
            if isExpired {
                isDone.signal()
            } else {
                // It lasts as long as this block does, on a queue of its own.
                isDone.wait()
            }
        }
    }

    func end() {
        isDone.signal()
    }
}
