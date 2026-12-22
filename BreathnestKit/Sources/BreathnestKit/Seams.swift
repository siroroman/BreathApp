/// Yields the current time once per screen frame while a Session runs (ADR 0002). The app's adapter is a display
/// link; a test hands its own stream. The Kit holds no timer.
public protocol Ticker: Sendable {
    /// A new stream each call. It ends when the consuming task is cancelled.
    func ticks() -> AsyncStream<ContinuousClock.Instant>
}

/// Keeps the screen on while a Session runs. `setAwake(false)` releases it and is safe to call twice.
@MainActor
public protocol ScreenAwake {
    func setAwake(_ isAwake: Bool)
}

/// Plays the Sound plan of one Phase with the chosen sound: each event is the tone of its cue, played `time` after
/// the call, so the ticks of a hold land with the haptic ticks. A new `play` replaces what is still playing. `stop`
/// silences everything, the voice included, and releases the audio session, for Pause, Stop and Done. The app's adapter
/// is `AVAudioPlayer`; it does nothing when no audio route is available.
@MainActor
public protocol SoundPlayer {
    func play(_ sound: SoundID, events: [SoundEvent])
    func stop()
    /// Says `cue`, over the tones of the Phase and not instead of them. A new one replaces the one still being said.
    /// Says nothing by default.
    func speak(_ cue: VoiceCue)
    /// The end of a Session that the voice announces: silences the tones and ends the keep-alive, says `cue` to its end
    /// and then releases the audio session. Calls `stop` by default.
    func finish(with cue: VoiceCue)
    /// Holds the audio session open under the cues while the scene is not active, so the app keeps running in the
    /// background (ADR 0004). `stop` ends it. Does nothing by default.
    func startKeepAlive()
    /// Ends what `startKeepAlive` started, and leaves the cues that play. Does nothing by default.
    func stopKeepAlive()
    /// One value each time the audio session is interrupted (a call, Siri): the Session pauses. Empty by default.
    func interruptions() -> AsyncStream<Void>
}

public extension SoundPlayer {
    func speak(_: VoiceCue) {}
    func finish(with _: VoiceCue) { stop() }
    func startKeepAlive() {}
    func stopKeepAlive() {}
    func interruptions() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
}

/// The Live Activity of a Session (ADR 0004). `start` shows it, `update` follows a Phase change, Pause or Resume,
/// `end` removes it. The app's adapter is ActivityKit; each call is safe to repeat and does nothing where Live
/// Activities are off. The name is the text of the Exercise, looked up by the caller.
@MainActor
public protocol SessionActivity {
    func start(exerciseName: String, pattern: Pattern, state: SessionActivityState)
    func update(_ state: SessionActivityState)
    func end()
}

/// Plays the Haptic plan on the phone. `play` starts one Phase's haptic; `stop` silences what is playing, for
/// Pause, Stop and Done. The app's adapter is Core Haptics and does nothing where it is unsupported.
@MainActor
public protocol HapticPlayer {
    func play(_ events: [HapticEvent])
    /// One plain vibration, for a Phase that starts while the app is not on screen, where Core Haptics is silent.
    func pulse()
    func stop()
}
