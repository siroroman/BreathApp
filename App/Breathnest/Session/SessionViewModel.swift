import BreathnestKit
import Foundation
import Observation

/// Apple Health and the wall clock that stamps what a completed Session writes. The app passes `.now`; a test
/// passes a fixed date.
struct HealthRecording {
    let access: any HealthAccess
    let now: () -> Date
}

/// The state of one running Session: owns the engine, feeds it the time and releases the screen. Holds no text
/// (ADR 0002). The ticker task is started by `run(ticker:)` and cancelled when the Session ends.
@MainActor
@Observable
final class SessionViewModel {
    enum Stage: Hashable {
        case leadIn, breathing, completed, stopped
    }

    let exercise: Exercise
    private(set) var snapshot: SessionEngine.Snapshot
    /// Set by Done on the Live Activity: the screen closes.
    private(set) var isDismissed = false

    @ObservationIgnored private var engine: SessionEngine
    @ObservationIgnored private let screenAwake: any ScreenAwake
    @ObservationIgnored private let haptics: any HapticPlayer
    @ObservationIgnored private let sounds: any SoundPlayer
    /// Read at each Phase start, so a change in the Session menu applies from the next Phase on.
    @ObservationIgnored private let settings: AppSettingsStore
    /// How many Phases have started, counted over every Cycle; the Pattern's Phase index is this modulo its length.
    @ObservationIgnored private var phasesStarted = 0
    @ObservationIgnored private let speed: Double
    @ObservationIgnored private let origin: ContinuousClock.Instant
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Kept so that Start again can run the Session once more.
    @ObservationIgnored private var ticker: (any Ticker)?
    /// Called once, when the Session completes, with its exact length. A stopped Session never calls it (#58).
    @ObservationIgnored private let onCompleted: (@MainActor (Duration) -> Void)?
    @ObservationIgnored private var hasReportedCompletion = false
    /// Writes Mindful Minutes to Apple Health; nil where the app has no Health seam (previews, older tests).
    @ObservationIgnored private let health: HealthRecording?
    /// The write of a completed Session, kept so a test can await it.
    @ObservationIgnored private(set) var healthWrite: Task<Void, Never>?
    /// The Live Activity and the name it shows (ADR 0004); nil in previews and older tests.
    @ObservationIgnored private let activity: (any SessionActivity)?
    @ObservationIgnored private let activityName: String
    /// The wall clock the Live Activity's dates come from. The app passes `.now`; a test passes a fixed date.
    @ObservationIgnored private let wallNow: () -> Date
    @ObservationIgnored private var isSceneActive = true
    @ObservationIgnored private var isActivityStarted = false
    /// The Live Activity is updated when this changes, and shows nothing else that could.
    @ObservationIgnored private var lastActivityState: SessionEngine.State?
    /// Set when the Session completes with the voice on: it ends with the closing phrase.
    @ObservationIgnored private var isClosingPhraseDue = false
    /// The Session releases once when it completes or stops; a later tick must not cut the closing phrase.
    @ObservationIgnored private var hasEnded = false
    @ObservationIgnored private var interruptionTask: Task<Void, Never>?
    /// Speaks to VoiceOver; nil in previews and older tests.
    @ObservationIgnored private let announcer: (any SessionAnnouncer)?
    @ObservationIgnored private var hasAnnouncedStart = false

    /// `speed` scales the time fed to the engine; the app passes 1 except for the DEBUG launch argument.
    init(
        exercise: Exercise, requested: Duration, screenAwake: any ScreenAwake, haptics: any HapticPlayer,
        sounds: any SoundPlayer, settings: AppSettingsStore, health: HealthRecording? = nil, speed: Double = 1,
        startedAt: ContinuousClock.Instant, onCompleted: (@MainActor (Duration) -> Void)? = nil,
        activity: (any SessionActivity)? = nil, activityName: String = "", wallNow: @escaping () -> Date = { .now },
        announcer: (any SessionAnnouncer)? = nil
    ) {
        self.announcer = announcer
        self.activity = activity
        self.activityName = activityName
        self.wallNow = wallNow
        self.onCompleted = onCompleted
        self.exercise = exercise
        self.screenAwake = screenAwake
        self.haptics = haptics
        self.sounds = sounds
        self.settings = settings
        self.health = health
        self.speed = speed
        self.requested = requested
        ring = ProgressRing(pattern: exercise.pattern)
        origin = startedAt
        engine = SessionEngine(exercise: exercise, requested: requested, startingAt: startedAt)
        snapshot = engine.snapshot
    }

    var stage: Stage {
        switch snapshot.state {
        case .leadIn: .leadIn
        case .breathing: .breathing
        case .completed: .completed
        case .stopped: .stopped
        case .paused: snapshot.phase == nil && snapshot.leadInLeft > .zero ? .leadIn : .breathing
        }
    }

    var isPaused: Bool { snapshot.state == .paused }
    var phaseKind: PhaseKind? { snapshot.phase?.kind }
    var timeLeft: Duration { snapshot.timeLeft }
    var secondsLeftInPhase: Int { snapshot.secondsLeftInPhase }
    /// 0 (empty) to 1 (full) for the torus; 0 in the Lead-in and after the end.
    var breathLevel: Double { snapshot.breathLevel }
    var cycleCount: Int { snapshot.cycleCount }
    /// The ring of the Exercise's Pattern, laid out once.
    let ring: ProgressRing
    /// What is lit on `ring`; nothing in the Lead-in.
    var ringFills: [ProgressRing.ArcFill] {
        ring.fills(phaseIndex: snapshot.phaseIndex, fractionOfPhase: snapshot.fractionOfPhase)
    }

    var sessionLength: SessionLength { exercise.sessionLength(for: requested) }
    var totalLength: Duration { sessionLength.totalLength }
    @ObservationIgnored private let requested: Duration

    /// The Lead-in time left rounded up: 3, 2, 1.
    var leadInDigit: Int {
        let seconds = snapshot.leadInLeft / .seconds(1)
        return Int(seconds.rounded(.up))
    }

    /// Keeps the screen on from Start.
    func begin() {
        screenAwake.setAwake(true)
        announceStart()
        startActivity()
        // The buttons of the Live Activity (ADR 0004).
        SessionRemote.handler = { [weak self] command in
            guard let self else { return }
            switch command {
            case .pauseOrResume: isPaused ? resume(now: .now) : pause(now: .now)
            case .finish: stop(now: .now)
            case .startAgain:
                // A suspended app may not yet know that the time ran out.
                catchUp(now: .now)
                if isPaused { return resendActivity() }
                restart(now: .now)
            case .done:
                catchUp(now: .now)
                if isPaused { return resendActivity() }
                guard stage == .completed else { return }
                end()
                isDismissed = true
            }
        }
    }

    /// Reads the ticker until the Session ends or the task is cancelled.
    func run(ticker: any Ticker) {
        self.ticker = ticker
        task?.cancel()
        task = Task { [weak self] in
            for await instant in ticker.ticks() {
                guard let self, !Task.isCancelled else { return }
                tick(now: instant)
            }
        }
        interruptionTask?.cancel()
        interruptionTask = Task { [weak self, sounds] in
            for await _ in sounds.interruptions() {
                guard let self, !Task.isCancelled else { return }
                if !isPaused { announcer?.announce(.paused) }
                pause(now: .now)
            }
        }
    }

    func tick(now: ContinuousClock.Instant) {
        handle(engine.advance(to: fed(now)))
        refresh()
    }

    func pause(now: ContinuousClock.Instant) {
        handle(engine.pause(at: fed(now)), plays: false)
        haptics.stop()
        sounds.stop()
        refresh()
    }

    func resume(now: ContinuousClock.Instant) {
        engine.resume(at: fed(now))
        // Pause released the audio session. Resumed from the Lock Screen, the app must be kept running again.
        if !isSceneActive, isAudioOn { sounds.startKeepAlive() }
        refresh()
    }

    /// The Haptics switch of the Session menu: saves it, and switching it off silences the haptic that is playing,
    /// not only the Phases after it. Switching it on plays nothing until the next Phase starts.
    func setHaptics(isOn: Bool) {
        settings.setHaptics(isOn: isOn)
        if !isOn { haptics.stop() }
    }

    /// The scene left or came back to `.active` (lock, Home, Control Center, app switch). The Session does not
    /// pause (ADR 0004). With Sound or Voice on the audio session is held open while away, so the app keeps running;
    /// with both off the app is suspended. On
    /// return the time since the last tick is caught up at once, with no haptic, sound or voice for what it crossed.
    func sceneChanged(isActive: Bool, now: ContinuousClock.Instant) {
        guard isActive != isSceneActive else { return }
        isSceneActive = isActive
        if isActive {
            sounds.stopKeepAlive()
            catchUp(now: now)
        } else {
            // Left running, the pattern would be suspended with the app and go on at the return, out of step.
            haptics.stop()
            if isAudioOn { sounds.startKeepAlive() }
        }
    }

    func stop(now: ContinuousClock.Instant) {
        handle(engine.stop(at: fed(now)), plays: false)
        refresh()
    }

    /// Releases the screen and the ticker, silences everything and ends the Live Activity, for when the cover goes
    /// away by any path.
    func end() {
        release(saying: nil)
        endActivity()
    }

    /// Runs a completed Session again, the same Exercise for the same length, on its Live Activity.
    func restart(now: ContinuousClock.Instant) {
        guard stage == .completed else { return }
        sounds.stop()
        engine = SessionEngine(exercise: exercise, requested: requested, startingAt: fed(now))
        snapshot = engine.snapshot
        phasesStarted = 0
        hasReportedCompletion = false
        healthWrite = nil
        isClosingPhraseDue = false
        hasEnded = false
        hasAnnouncedStart = false
        screenAwake.setAwake(true)
        announceStart()
        if !isSceneActive, isAudioOn { sounds.startKeepAlive() }
        pushActivity()
        if let ticker { run(ticker: ticker) }
    }

    /// Takes the engine to `now` with no haptic, sound or voice for what the time crossed.
    private func catchUp(now: ContinuousClock.Instant) {
        handle(engine.advance(to: fed(now)), plays: false)
        refresh()
    }

    /// Releases the screen and the ticker. With a `phrase` the voice says it to its end, else everything is silenced.
    private func release(saying phrase: VoiceCue?) {
        task?.cancel()
        task = nil
        interruptionTask?.cancel()
        interruptionTask = nil
        haptics.stop()
        if let phrase {
            sounds.finish(with: phrase)
        } else {
            sounds.stop()
        }
        screenAwake.setAwake(false)
    }

    private func endActivity() {
        SessionRemote.handler = nil
        if isActivityStarted {
            isActivityStarted = false
            activity?.end()
        }
    }

    /// A completed Session, and only that (Stop means stop), goes to Apple Health once, when access is allowed.
    private func writeMindfulMinutes() {
        guard healthWrite == nil, let health else { return }
        let end = health.now()
        let start = end.addingTimeInterval(-(totalLength / .seconds(1)))
        healthWrite = Task { await health.access.saveMindfulSession(from: start, to: end) }
    }

    private func fed(_ now: ContinuousClock.Instant) -> ContinuousClock.Instant {
        speed == 1 ? now : origin.advanced(by: (now - origin) * speed)
    }

    /// Plays the haptic, the sound and the voice of each Phase the time crossed, at its start. Every Phase is counted,
    /// but a batch that pauses, stops or completes the Session plays none: it would be cut at once. A haptic plays for
    /// every Phase a long gap crossed; a sound and the voice only for the last one, so they do not pile up. Completion
    /// only notes that the closing phrase is due, `refresh` asks for it. The switches and the chosen sound are read
    /// now.
    private func handle(_ transitions: [SessionEngine.Transition], plays: Bool = true) {
        let pattern = exercise.pattern
        let isPlaying = plays && !transitions.contains(.completed)
        // Off screen Core Haptics is silent and the system vibration cannot follow a Phase, so there is none until
        // the app is back (ADR 0004).
        let isHapticsPlaying = isPlaying && isSceneActive && settings.settings.isHapticsOn
        var soundEvents: [SoundEvent] = []
        var voiceCue: VoiceCue?
        var phaseKind: PhaseKind?
        if plays, transitions.contains(.completed) { isClosingPhraseDue = settings.settings.isVoiceOn }
        for transition in transitions {
            guard case let .phaseStarted(kind) = transition else { continue }
            let phaseIndex = phasesStarted % pattern.phases.count
            phasesStarted += 1
            guard isPlaying else { continue }
            if isHapticsPlaying {
                haptics.play(pattern.hapticEvents(for: transition, phaseIndex: phaseIndex).map { $0.sped(by: speed) })
            }
            let events = pattern.soundEvents(for: transition, phaseIndex: phaseIndex)
            if !events.isEmpty { soundEvents = events.map { $0.sped(by: speed) } }
            voiceCue = VoiceCue(for: transition)
            phaseKind = kind
        }
        if !soundEvents.isEmpty, settings.settings.isSoundOn {
            sounds.play(settings.settings.soundID, events: soundEvents)
        }
        if let voiceCue, settings.settings.isVoiceOn { sounds.speak(voiceCue) }
        if plays, isSceneActive {
            announce(phase: isPlaying ? phaseKind : nil, isCompleted: transitions.contains(.completed))
        }
    }

    private func announceStart() {
        guard !hasAnnouncedStart else { return }
        hasAnnouncedStart = true
        announcer?.announce(.starting)
    }

    /// With the Voice switch on the recording says the Phase and the closing phrase, so VoiceOver stays quiet for
    /// them. A rest has no recording and is announced.
    private func announce(phase: PhaseKind?, isCompleted: Bool) {
        let isVoiceOn = settings.settings.isVoiceOn
        if isCompleted {
            if !isVoiceOn { announcer?.announce(.completed) }
        } else if let phase, !isVoiceOn || VoiceCue(for: .phaseStarted(phase)) == nil {
            announcer?.announce(.phase(phase))
        }
    }

    /// Whether the Session makes a sound of any kind, which is what keeps the app running in the background.
    private var isAudioOn: Bool { settings.settings.isSoundOn || settings.settings.isVoiceOn }

    private func activityState() -> SessionActivityState {
        SessionActivityState(snapshot: engine.snapshot, total: totalLength, now: wallNow())
    }

    private func startActivity() {
        guard let activity, !isActivityStarted else { return }
        isActivityStarted = true
        lastActivityState = snapshot.state
        activity.start(exerciseName: activityName, state: activityState())
    }

    /// A paused card shows neither button, so one that was pressed comes from a pause iOS refused to show off
    /// screen. During the press iOS takes the update.
    private func resendActivity() {
        lastActivityState = nil
        pushActivity()
    }

    private func pushActivity() {
        guard isActivityStarted, stage != .stopped else { return }
        guard snapshot.state != lastActivityState else { return }
        lastActivityState = snapshot.state
        activity?.update(activityState())
    }

    private func refresh() {
        snapshot = engine.snapshot
        pushActivity()
        if stage == .completed, !hasReportedCompletion {
            hasReportedCompletion = true
            onCompleted?(totalLength)
        }
        if stage == .completed { writeMindfulMinutes() }
        if stage == .completed || stage == .stopped, !hasEnded {
            hasEnded = true
            release(saying: isClosingPhraseDue ? .complete : nil)
        }
        // A completed Session keeps its Live Activity, which offers Start again, until Done.
        if stage == .stopped { endActivity() }
    }
}

extension SessionViewModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}
