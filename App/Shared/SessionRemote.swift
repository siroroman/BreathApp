import AppIntents

/// What the Live Activity asks of the running Session (ADR 0004).
enum SessionCommand: Sendable {
    case pauseOrResume, finish
}

/// The two buttons of the Live Activity. A `LiveActivityIntent` runs in the app's process, so `perform` reaches the
/// running Session through `SessionRemote.handler`, which the Session sets while it runs. In the extension nothing
/// sets it and the intent is only a button's label.
enum SessionRemote {
    @MainActor static var handler: (@MainActor (SessionCommand) -> Void)?
}

struct PauseResumeSessionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "session.pause"

    func perform() async throws -> some IntentResult {
        await MainActor.run { SessionRemote.handler?(.pauseOrResume) }
        return .result()
    }
}

struct FinishSessionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "activity.finish"

    func perform() async throws -> some IntentResult {
        await MainActor.run { SessionRemote.handler?(.finish) }
        return .result()
    }
}
