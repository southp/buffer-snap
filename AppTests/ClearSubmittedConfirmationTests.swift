import Foundation
import Testing

@testable import BufferSnap

struct ClearSubmittedConfirmationTests {
    @Test func saysHowManyAndThatTheyStayInBuffer() {
        let confirmation = ClearSubmittedConfirmation(ideaCount: 3)
        let message = String(localized: confirmation.message)

        #expect(String(localized: confirmation.title) == "Clear 3 submitted ideas?")
        #expect(message == "They stay in Buffer, and are only removed from this iPhone.")
    }

    @Test func usesTheSingularForOneIdea() {
        let confirmation = ClearSubmittedConfirmation(ideaCount: 1)
        let message = String(localized: confirmation.message)

        #expect(String(localized: confirmation.title) == "Clear 1 submitted idea?")
        #expect(message == "It stays in Buffer, and is only removed from this iPhone.")
    }
}
