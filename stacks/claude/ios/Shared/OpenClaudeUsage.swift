import AppIntents

/// What the Control Center button does. iOS runs it in the app, so both targets need it.
struct OpenClaudeUsage: AppIntent {
    static let title: LocalizedStringResource = "Open Claude Usage"
    static let openAppWhenRun = true
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult { .result() }
}
