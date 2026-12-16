import Foundation

extension SubmissionQueue {
    /// How a pass through the queue goes on, or why it stops.
    enum Step: Equatable {
        case keepGoing
        case nothingLeft
        case waiting(until: Date)
        case retryLater
        /// Like `retryLater`, because there was no connection.
        case offline
        case rateLimited(retryAfter: TimeInterval?)
        case sessionLost
    }
}

extension SubmissionQueue.Step {
    /// Why a pass ends when there's nothing it can send.
    init(doneFor plan: SubmissionPlan) {
        if case .wait(let date) = plan {
            self = .waiting(until: date)
        } else {
            self = .nothingLeft
        }
    }

    var isDoneForNow: Bool {
        switch self {
        case .nothingLeft, .waiting:
            true
        case .keepGoing, .retryLater, .offline, .rateLimited, .sessionLost:
            false
        }
    }
}
