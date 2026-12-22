import AppIntents

/// What the Live Activity asks of the running Session (ADR 0004).
enum SessionCommand: Sendable {
    case pauseOrResume, finish, startAgain, done
}

/// The buttons of the Live Activity. A `LiveActivityIntent` runs in the app's process, so `perform` reaches the
/// running Session through `SessionRemote.handler`, which the Session sets until it is stopped or closed. In the
/// extension nothing sets it and the intent is only a button's label. They are `AudioPlaybackIntent`s that need no
/// authentication, so that they can work on a locked phone and start the audio from the background.
enum SessionRemote {
    @MainActor static var handler: (@MainActor (SessionCommand) -> Void)?
}

struct PauseResumeSessionIntent: AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "session.pause"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        await MainActor.run { SessionRemote.handler?(.pauseOrResume) }
        return .result()
    }
}

struct FinishSessionIntent: AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "activity.finish"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        await MainActor.run { SessionRemote.handler?(.finish) }
        return .result()
    }
}

struct StartSessionAgainIntent: AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "activity.startAgain"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        await MainActor.run { SessionRemote.handler?(.startAgain) }
        return .result()
    }
}

struct DoneSessionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "session.done"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        await MainActor.run { SessionRemote.handler?(.done) }
        return .result()
    }
}
