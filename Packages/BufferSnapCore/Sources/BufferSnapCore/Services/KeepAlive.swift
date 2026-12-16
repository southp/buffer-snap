/// Keeps the app's process running while it's off screen and something still has to finish, such as a dictation's last
/// words, a camera session's last picture, the save and the send. The app's is a UIKit background task.
@MainActor
public protocol KeepAlive: AnyObject {
    /// Asks iOS for time, unless it's still giving some. iOS can end it before `end()`, so ask again whenever something
    /// new has to finish.
    func begin()
    func end()
}

/// A `KeepAlive` that counts, for tests and previews.
@MainActor
public final class MockKeepAlive: KeepAlive {
    /// How often it asked for time, not counting the calls while there was some.
    public private(set) var beginCount = 0
    /// Whether it's holding the process awake now.
    public private(set) var isHolding = false

    public init() {}

    public func begin() {
        guard !isHolding else {
            return
        }
        isHolding = true
        beginCount += 1
    }

    public func end() {
        isHolding = false
    }

    /// Ends the time early, as iOS does when it has had enough.
    public func expire() {
        isHolding = false
    }
}
