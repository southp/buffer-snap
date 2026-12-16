/// Keeps the app's process running while it's off screen and something still has to finish, such as a dictation's last
/// words, a camera session's last picture, the save and the send. The app's is a UIKit background task.
@MainActor
public protocol KeepAlive: AnyObject {
    func begin()
    func end()
}

/// A `KeepAlive` that counts, for tests and previews.
@MainActor
public final class MockKeepAlive: KeepAlive {
    public private(set) var beginCount = 0
    public private(set) var endCount = 0

    public init() {}

    /// Whether it's holding the process awake now.
    public var isHolding: Bool {
        beginCount > endCount
    }

    public func begin() {
        beginCount += 1
    }

    public func end() {
        endCount += 1
    }
}
