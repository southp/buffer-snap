import AppIntents

/// Throwaway code for #170: opens the app on a bare camera, to time it.
struct SnapIdeaIntent: AppIntent {
    static let title: LocalizedStringResource = "Snap an Idea"
    static let isDiscoverable = false
    static let openAppWhenRun = true

    /// Set by the app at launch. It stays `nil` in the widget's process.
    @MainActor static var onRun: (@MainActor () -> Void)?

    @MainActor
    func perform() async throws -> some IntentResult {
        Self.onRun?()
        return .result()
    }
}
