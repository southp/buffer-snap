import BufferSnapInbox
import SwiftUI
import Testing

/// What the share extension shows, rendered to AppTests/__Snapshots__/ShareViewTests/. Its sheet covers nearly all of
/// the screen.
@MainActor
struct ShareViewTests {
    @Test func saving() {
        assertScreenSnapshot(of: view(.saving(number: 1, total: 1)), named: "one")
        assertScreenSnapshot(of: view(.saving(number: 12, total: 30)), named: "several")
        assertScreenSnapshot(of: view(.saving(number: 2, total: 3), isTakingLong: true), named: "takingLong")
    }

    @Test func saved() {
        assertScreenSnapshot(of: view(.saved(count: 5)), named: "saved")
        assertScreenSnapshot(of: view(.saved(count: 5)), named: "saved-dark", appearance: .dark)
        assertScreenSnapshot(of: view(.saved(count: 1), leavesSomethingOut: true), named: "withoutTheLink")
    }

    /// Every problem says what would help.
    @Test(arguments: ShareProblem.allCases)
    func notSaved(problem: ShareProblem) {
        assertScreenSnapshot(of: view(.notSaved(total: 3, problem)), named: "\(problem)")
    }

    @Test func savedSome() {
        let some = view(.savedSome(saved: 4, total: 5, missing: [3...3], .notAvailable))
        assertScreenSnapshot(of: some, named: "savedSome")
        assertScreenSnapshot(of: some, named: "savedSome-dark", appearance: .dark)
        let full = view(.savedSome(saved: 10, total: 30, missing: [2...2, 12...30], .iPhoneFull))
        assertScreenSnapshot(of: full, named: "iPhoneFull")
    }

    /// The longest text there is, at the largest size, which has to scroll.
    @Test func largeText() {
        let some = view(.savedSome(saved: 4, total: 5, missing: [3...3], .notAvailable))
        assertScreenSnapshot(of: some.dynamicTypeSize(.xxxLarge), named: "xxxLarge")
        assertScreenSnapshot(of: some.dynamicTypeSize(.accessibility5), named: "largest")
        assertScreenSnapshot(
            of: view(.saving(number: 12, total: 30), isTakingLong: true).dynamicTypeSize(.accessibility5),
            named: "largestSaving")
    }

    /// In Traditional Chinese.
    @Test func traditionalChinese() {
        assertScreenSnapshot(
            of: view(.saving(number: 12, total: 30)), named: "several-zh-Hant", locale: .traditionalChinese)
        assertScreenSnapshot(of: view(.saved(count: 5)), named: "saved-zh-Hant", locale: .traditionalChinese)
        let some = view(.savedSome(saved: 4, total: 5, missing: [3...3], .notAvailable))
        assertScreenSnapshot(of: some, named: "savedSome-zh-Hant", locale: .traditionalChinese)
    }

    private func view(
        _ phase: ShareSession.Phase, isTakingLong: Bool = false, leavesSomethingOut: Bool = false
    ) -> some View {
        ShareView(
            phase: phase, isTakingLong: isTakingLong, leavesSomethingOut: leavesSomethingOut, onCancel: {},
            onClose: {})
    }
}
