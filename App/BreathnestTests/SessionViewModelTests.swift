import BreathnestKit
import BreathnestKitTesting
import Foundation
import Testing

@testable import Breathnest

@MainActor
private final class FakeScreenAwake: ScreenAwake {
    private(set) var isAwake = false
    func setAwake(_ isAwake: Bool) {
        self.isAwake = isAwake
    }
}

@MainActor
private final class RecordingHaptics: HapticPlayer {
    private(set) var played: [[HapticEvent]] = []
    private(set) var stopCount = 0
    private(set) var pulseCount = 0
    func play(_ events: [HapticEvent]) {
        played.append(events)
    }

    func pulse() {
        pulseCount += 1
    }

    func stop() {
        stopCount += 1
    }
}

@MainActor
private final class RecordingSounds: SoundPlayer {
    private(set) var plays: [(sound: SoundID, events: [SoundEvent])] = []
    private(set) var stopCount = 0
    private(set) var spoken: [VoiceCue] = []
    private(set) var finished: [VoiceCue] = []
    var played: [SoundID] { plays.map(\.sound) }
    var cues: [[SoundCue]] { plays.map { $0.events.map(\.cue) } }
    func play(_ sound: SoundID, events: [SoundEvent]) {
        plays.append((sound, events))
    }

    func stop() {
        stopCount += 1
    }

    func speak(_ cue: VoiceCue) {
        spoken.append(cue)
    }

    func finish(with cue: VoiceCue) {
        finished.append(cue)
    }

    private(set) var keepAliveStarts = 0
    private(set) var keepAliveStops = 0
    func startKeepAlive() {
        keepAliveStarts += 1
    }

    func stopKeepAlive() {
        keepAliveStops += 1
    }

    private var interruption: AsyncStream<Void>.Continuation?
    func interruptions() -> AsyncStream<Void> {
        AsyncStream { interruption = $0 }
    }

    var isListening: Bool { interruption != nil }
    func interrupt() {
        interruption?.yield()
    }
}

private struct IdleTicker: Ticker {
    func ticks() -> AsyncStream<ContinuousClock.Instant> { AsyncStream { _ in } }
}

@MainActor
private final class RecordingActivity: SessionActivity {
    private(set) var started: [(name: String, state: SessionActivityState)] = []
    private(set) var updates: [SessionActivityState] = []
    private(set) var endCount = 0
    var latest: SessionActivityState? { updates.last ?? started.last?.state }
    func start(exerciseName: String, pattern _: Pattern, state: SessionActivityState) {
        started.append((exerciseName, state))
    }

    func update(_ state: SessionActivityState) {
        updates.append(state)
    }

    func end() {
        endCount += 1
    }
}

@MainActor
@Suite struct SessionViewModelTests {
    private let origin = ContinuousClock.now

    private func at(_ seconds: Double) -> ContinuousClock.Instant {
        origin.advanced(by: .seconds(seconds))
    }

    private func make(
        _ exercise: Exercise = .box, requested: Duration = .seconds(60), speed: Double = 1
    ) -> (SessionViewModel, FakeScreenAwake) {
        let awake = FakeScreenAwake()
        let viewModel = SessionViewModel(
            exercise: exercise, requested: requested, screenAwake: awake, haptics: RecordingHaptics(),
            sounds: RecordingSounds(), settings: AppSettingsStore(store: InMemoryDocumentStore()), speed: speed,
            startedAt: origin
        )
        return (viewModel, awake)
    }

    private func makeWithHaptics(
        _ exercise: Exercise = .box, requested: Duration = .seconds(60), isHapticsOn: Bool = true, speed: Double = 1
    ) -> (SessionViewModel, RecordingHaptics) {
        let (viewModel, haptics, _) = makeWithSettings(
            exercise, requested: requested, isHapticsOn: isHapticsOn, speed: speed
        )
        return (viewModel, haptics)
    }

    private func makeWithSettings(
        _ exercise: Exercise = .box, requested: Duration = .seconds(60), isHapticsOn: Bool = true, speed: Double = 1
    ) -> (SessionViewModel, RecordingHaptics, AppSettingsStore) {
        let haptics = RecordingHaptics()
        let settings = AppSettingsStore(store: InMemoryDocumentStore())
        settings.setHaptics(isOn: isHapticsOn)
        let viewModel = SessionViewModel(
            exercise: exercise, requested: requested, screenAwake: FakeScreenAwake(), haptics: haptics,
            sounds: RecordingSounds(), settings: settings, speed: speed, startedAt: origin
        )
        return (viewModel, haptics, settings)
    }

    /// What the Kit's Haptic plan asks for at the start of the box Phase at `index`.
    private func plan(_ index: Int) -> [HapticEvent] {
        let pattern = Exercise.box.pattern
        return pattern.hapticEvents(for: .phaseStarted(pattern.phases[index].kind), phaseIndex: index)
    }

    private func makeReporting(_ report: @escaping @MainActor (Duration) -> Void) -> SessionViewModel {
        SessionViewModel(
            exercise: .box, requested: .seconds(60), screenAwake: FakeScreenAwake(), haptics: RecordingHaptics(),
            sounds: RecordingSounds(), settings: AppSettingsStore(store: InMemoryDocumentStore()),
            startedAt: origin, onCompleted: report
        )
    }

    @Test func aCompletedSessionReportsItsExactLengthOnce() {
        var lengths: [Duration] = []
        let viewModel = makeReporting { lengths.append($0) }
        viewModel.tick(now: at(600))
        viewModel.tick(now: at(700))
        #expect(viewModel.stage == .completed)
        #expect(lengths == [.seconds(64)])
    }

    @Test func aStoppedSessionReportsNothing() {
        var lengths: [Duration] = []
        let viewModel = makeReporting { lengths.append($0) }
        viewModel.tick(now: at(20))
        viewModel.stop(now: at(21))
        viewModel.tick(now: at(600))
        #expect(viewModel.stage == .stopped)
        #expect(lengths.isEmpty)
    }

    @Test func opensInTheLeadInShowingTheFullLengthAndTheDigitThree() {
        let (viewModel, _) = make()
        #expect(viewModel.stage == .leadIn)
        #expect(viewModel.timeLeft == .seconds(64))
        #expect(viewModel.leadInDigit == 3)
        #expect(viewModel.phaseKind == nil)
    }

    @Test func theDigitIsTheLeadInTimeLeftRoundedUp() {
        let (viewModel, _) = make()
        viewModel.tick(now: at(0.5))
        #expect(viewModel.leadInDigit == 3)
        viewModel.tick(now: at(1.5))
        #expect(viewModel.leadInDigit == 2)
        viewModel.tick(now: at(2.5))
        #expect(viewModel.leadInDigit == 1)
    }

    @Test func theBreathLevelIsZeroInTheLeadInRisesOnInhaleAndIsZeroAfterTheEnd() {
        let (viewModel, _) = make()
        #expect(viewModel.breathLevel == 0)
        viewModel.tick(now: at(5.5))
        #expect(viewModel.breathLevel > 0)
        #expect(viewModel.breathLevel < 1)
        viewModel.tick(now: at(600))
        #expect(viewModel.stage == .completed)
        #expect(viewModel.breathLevel == 0)
    }

    @Test func afterTheLeadInThePhasesFollowThePattern() {
        let (viewModel, _) = make()
        viewModel.tick(now: at(3.5))
        #expect(viewModel.stage == .breathing)
        #expect(viewModel.phaseKind == .inhale)
        viewModel.tick(now: at(7.5))
        #expect(viewModel.phaseKind == .hold)
        #expect(viewModel.timeLeft == .seconds(59.5))
    }

    @Test func pauseFreezesTheLeadInAndResumeContinuesFromThere() {
        let (viewModel, _) = make()
        viewModel.tick(now: at(1))
        viewModel.pause(now: at(1))
        viewModel.tick(now: at(30))
        #expect(viewModel.isPaused)
        #expect(viewModel.leadInDigit == 2)
        viewModel.resume(now: at(30))
        viewModel.tick(now: at(30.5))
        #expect(!viewModel.isPaused)
        #expect(viewModel.leadInDigit == 2)
        viewModel.tick(now: at(32))
        #expect(viewModel.stage == .breathing)
    }

    @Test func pauseFreezesAPhaseExactly() {
        let (viewModel, _) = make()
        viewModel.tick(now: at(8))
        viewModel.pause(now: at(8))
        let frozen = viewModel.timeLeft
        viewModel.tick(now: at(500))
        #expect(viewModel.timeLeft == frozen)
        #expect(viewModel.phaseKind == .hold)
    }

    @Test func leavingTheActiveSceneDoesNotPauseAndTheSessionKeepsItsTime() {
        let (viewModel, _) = make()
        viewModel.tick(now: at(8))
        viewModel.sceneChanged(isActive: false, now: at(8))
        #expect(!viewModel.isPaused)
        viewModel.tick(now: at(1000))
        #expect(viewModel.stage == .completed)
    }

    @Test func returningAfterABackgroundGapShowsThePhaseOfTheElapsedTime() {
        let (viewModel, _) = make(requested: .seconds(600))
        viewModel.tick(now: at(8))
        viewModel.sceneChanged(isActive: false, now: at(8))
        viewModel.sceneChanged(isActive: true, now: at(3 + 4 * 16 + 5))
        #expect(viewModel.stage == .breathing)
        #expect(viewModel.phaseKind == .hold)
        #expect(viewModel.timeLeft == viewModel.totalLength - .seconds(4 * 16 + 5))
    }

    @Test func theScreenStaysAwakeFromStartThroughPauseAndLeadIn() {
        let (viewModel, awake) = make()
        viewModel.begin()
        #expect(awake.isAwake)
        viewModel.pause(now: at(1))
        #expect(awake.isAwake)
    }

    @Test func theScreenIsReleasedWhenTheSessionCompletes() {
        let (viewModel, awake) = make()
        viewModel.begin()
        viewModel.tick(now: at(3 + 64))
        #expect(viewModel.stage == .completed)
        #expect(!awake.isAwake)
    }

    @Test func theScreenIsReleasedWhenTheSessionIsStopped() {
        let (viewModel, awake) = make()
        viewModel.begin()
        viewModel.tick(now: at(10))
        viewModel.stop(now: at(10))
        #expect(viewModel.stage == .stopped)
        #expect(!awake.isAwake)
    }

    @Test func theSpeedScalesTheTimeFedToTheEngine() {
        let (viewModel, _) = make(speed: 10)
        viewModel.tick(now: at(0.3))
        #expect(viewModel.stage == .breathing)
        viewModel.tick(now: at(0.3 + 6.4))
        #expect(viewModel.stage == .completed)
    }

    @Test func theSummaryNamesTheCyclesAndTheExactLength() {
        let (viewModel, _) = make(requested: .seconds(300))
        #expect(viewModel.cycleCount == 19)
        #expect(viewModel.totalLength == .seconds(304))
    }

    // MARK: Sounds

    private func makeWithSounds(
        isSoundOn: Bool = true, sound: SoundID = .softBell
    ) -> (SessionViewModel, RecordingSounds, AppSettingsStore) {
        let sounds = RecordingSounds()
        let settings = AppSettingsStore(store: InMemoryDocumentStore())
        settings.setSound(isOn: isSoundOn)
        settings.setSound(sound)
        let viewModel = SessionViewModel(
            exercise: .box, requested: .seconds(60), screenAwake: FakeScreenAwake(), haptics: RecordingHaptics(),
            sounds: sounds, settings: settings, startedAt: origin
        )
        return (viewModel, sounds, settings)
    }

    @Test func theLeadInPlaysNoSound() {
        let (viewModel, sounds, _) = makeWithSounds()
        viewModel.tick(now: at(1))
        viewModel.tick(now: at(2.9))
        #expect(sounds.played.isEmpty)
    }

    @Test func eachPhaseStartPlaysItsToneWithTheChosenSound() {
        let (viewModel, sounds, _) = makeWithSounds(sound: .chime)
        viewModel.tick(now: at(3.5))
        #expect(sounds.cues == [[.inhale]])
        viewModel.tick(now: at(7.5))
        #expect(sounds.cues == [[.inhale], [.tick, .tick, .tick, .tick]])
        viewModel.tick(now: at(11.5))
        viewModel.tick(now: at(15.5))
        viewModel.tick(now: at(19.5))
        #expect(sounds.cues.map(\.first) == [.inhale, .tick, .exhale, .tick, .inhale])
        #expect(Set(sounds.played) == [.chime])
    }

    @Test func theTicksOfAHoldAreAskedAtTheTimesOfItsHapticTicks() {
        let (viewModel, sounds, _) = makeWithSounds()
        viewModel.tick(now: at(7.5))
        let hold = Exercise.box.pattern.hapticEvents(for: .phaseStarted(.hold), phaseIndex: 1)
        #expect(sounds.plays.last?.events.map(\.time) == hold.map(\.time))
    }

    @Test func theSpeedScalesTheTimesOfTheTicks() {
        let sounds = RecordingSounds()
        let viewModel = SessionViewModel(
            exercise: .box, requested: .seconds(60), screenAwake: FakeScreenAwake(), haptics: RecordingHaptics(),
            sounds: sounds, settings: AppSettingsStore(store: InMemoryDocumentStore()), speed: 4, startedAt: origin
        )
        viewModel.tick(now: at(1.8))
        #expect(sounds.plays.last?.events.map(\.time) == [
            .zero,
            .milliseconds(250),
            .milliseconds(500),
            .milliseconds(750),
        ])
    }

    @Test func aPhaseThatIsStillRunningDoesNotPlayAgain() {
        let (viewModel, sounds, _) = makeWithSounds()
        viewModel.tick(now: at(3.5))
        viewModel.tick(now: at(4))
        viewModel.tick(now: at(6.9))
        #expect(sounds.cues == [[.inhale]])
    }

    @Test func aGapThatCrossesSeveralPhasesPlaysTheLastOneOnly() {
        let (viewModel, sounds, _) = makeWithSounds()
        viewModel.tick(now: at(3 + 8.5))
        #expect(sounds.cues == [[.exhale]])
    }

    @Test func completionPlaysNoSoundOfItsOwn() {
        let (viewModel, sounds, _) = makeWithSounds()
        for second in 1 ... 67 {
            viewModel.tick(now: at(Double(second)))
        }
        #expect(viewModel.stage == .completed)
        #expect(sounds.plays.count == 16)
    }

    @Test func withSoundOffNothingPlays() {
        let (viewModel, sounds, _) = makeWithSounds(isSoundOn: false)
        viewModel.tick(now: at(3.5))
        viewModel.tick(now: at(11.5))
        #expect(sounds.played.isEmpty)
    }

    @Test func theSoundSwitchAndTheChoiceAreReadAtTheCue() {
        let (viewModel, sounds, settings) = makeWithSounds(isSoundOn: false)
        viewModel.tick(now: at(3.5))
        settings.setSound(isOn: true)
        settings.setSound(.pulse)
        viewModel.tick(now: at(11.5))
        #expect(sounds.played == [.pulse])
    }

    @Test func stoppingTheSessionSilencesThePlayer() {
        let (viewModel, sounds, _) = makeWithSounds()
        viewModel.tick(now: at(8))
        viewModel.stop(now: at(8))
        #expect(sounds.played == [.softBell])
        #expect(sounds.stopCount == 1)
    }

    @Test func pauseSilencesThePlayerAndResumeDoesNotPlayTheRunningPhaseAgain() {
        let (viewModel, sounds, _) = makeWithSounds()
        viewModel.tick(now: at(8))
        viewModel.pause(now: at(8))
        #expect(sounds.stopCount == 1)
        viewModel.resume(now: at(9))
        viewModel.tick(now: at(10))
        #expect(sounds.played == [.softBell])
    }

    @Test func closingTheCoverMidSessionSilencesThePlayer() {
        let (viewModel, sounds, _) = makeWithSounds()
        viewModel.tick(now: at(8))
        viewModel.end()
        #expect(sounds.stopCount == 1)
    }

    // MARK: Haptics

    @Test func theLeadInPlaysNoHaptic() {
        let (viewModel, haptics) = makeWithHaptics()
        viewModel.tick(now: at(1))
        viewModel.tick(now: at(2.9))
        #expect(haptics.played.isEmpty)
    }

    @Test func eachPhaseRequestsItsHapticExactlyOnceAtItsStart() {
        let (viewModel, haptics) = makeWithHaptics()
        viewModel.tick(now: at(3.5))
        #expect(haptics.played == [plan(0)])
        viewModel.tick(now: at(4))
        viewModel.tick(now: at(6.9))
        #expect(haptics.played == [plan(0)])
        viewModel.tick(now: at(7.5))
        #expect(haptics.played == [plan(0), plan(1)])
    }

    @Test func theSpeedScalesTheTimesAndDurationsOfTheHaptic() {
        let (viewModel, haptics) = makeWithHaptics(speed: 10)
        viewModel.tick(now: at(0.4))
        let inhale = plan(0).map { $0.sped(by: 10) }
        #expect(haptics.played == [inhale])
        #expect(inhale.first?.duration == plan(0).first.map { $0.duration / 10 })
        viewModel.tick(now: at(0.8))
        #expect(haptics.played == [inhale, plan(1).map { $0.sped(by: 10) }])
    }

    @Test func theHapticsFollowThePhasesAroundEveryCycle() {
        let (viewModel, haptics) = makeWithHaptics()
        viewModel.tick(now: at(3 + 16.5))
        #expect(haptics.played.count == 5)
        #expect(haptics.played.last == plan(0))
    }

    @Test func aLongGapPlaysEveryPhaseItCrossedOnce() {
        let (viewModel, haptics) = makeWithHaptics()
        viewModel.tick(now: at(3 + 8.5))
        #expect(haptics.played == [plan(0), plan(1), plan(2)])
    }

    @Test func completionPlaysNoHapticOfItsOwn() {
        let (viewModel, haptics) = makeWithHaptics()
        for second in 1 ... 67 {
            viewModel.tick(now: at(Double(second)))
        }
        #expect(viewModel.stage == .completed)
        #expect(haptics.played.count == 16)
    }

    @Test func pauseStopsTheHapticEngine() {
        let (viewModel, haptics) = makeWithHaptics()
        viewModel.tick(now: at(8))
        viewModel.pause(now: at(8))
        #expect(haptics.stopCount == 1)
    }

    @Test func aPhaseThatStartsInTheBackgroundVibratesOnceWhileSoundKeepsTheAppRunning() {
        let (viewModel, haptics) = makeWithHaptics(requested: .seconds(600))
        viewModel.tick(now: at(3))
        viewModel.sceneChanged(isActive: false, now: at(4))
        viewModel.tick(now: at(3 + 4))
        #expect(haptics.played == [plan(0)])
        #expect(haptics.pulseCount == 1)
    }

    @Test func aPhaseThatStartsInTheBackgroundWithSoundOffPlaysNoHaptic() {
        let (viewModel, haptics, settings) = makeWithSettings(requested: .seconds(600))
        settings.setSound(isOn: false)
        viewModel.tick(now: at(3))
        viewModel.sceneChanged(isActive: false, now: at(4))
        viewModel.tick(now: at(3 + 4))
        #expect(haptics.played == [plan(0)])
        #expect(viewModel.phaseKind == .hold)
    }

    @Test func comingBackFromALongGapPlaysNoBurstOfHaptics() {
        let (viewModel, haptics) = makeWithHaptics(requested: .seconds(600))
        viewModel.tick(now: at(3))
        viewModel.sceneChanged(isActive: false, now: at(4))
        viewModel.sceneChanged(isActive: true, now: at(3 + 30))
        #expect(haptics.played == [plan(0)])
        viewModel.tick(now: at(3 + 32))
        #expect(haptics.played == [plan(0), plan(0)])
    }

    @Test func resumeDoesNotReplayThePhaseInProgressAndTheNextPhasePlays() {
        let (viewModel, haptics) = makeWithHaptics()
        viewModel.tick(now: at(8))
        viewModel.pause(now: at(8))
        viewModel.resume(now: at(100))
        viewModel.tick(now: at(100))
        viewModel.tick(now: at(102))
        #expect(haptics.played == [plan(0), plan(1)])
        viewModel.tick(now: at(100 + 3.5))
        #expect(haptics.played == [plan(0), plan(1), plan(2)])
    }

    @Test func pausingAcrossAPhaseStartPlaysNothingForIt() {
        let (viewModel, haptics) = makeWithHaptics()
        viewModel.pause(now: at(3.5))
        #expect(haptics.played.isEmpty)
        viewModel.resume(now: at(10))
        viewModel.tick(now: at(10 + 3.6))
        #expect(haptics.played == [plan(1)])
    }

    @Test func withTheSwitchOffNothingIsPlayed() {
        let (viewModel, haptics) = makeWithHaptics(isHapticsOn: false)
        viewModel.tick(now: at(3.5))
        viewModel.tick(now: at(3 + 8.5))
        viewModel.tick(now: at(3 + 64))
        #expect(haptics.played.isEmpty)
    }

    @Test func switchingHapticsOffMidSessionSilencesTheNextPhases() {
        let (viewModel, haptics, settings) = makeWithSettings()
        viewModel.tick(now: at(3.5))
        #expect(haptics.played == [plan(0)])
        settings.setHaptics(isOn: false)
        viewModel.tick(now: at(3 + 4.5))
        viewModel.tick(now: at(3 + 12.5))
        #expect(haptics.played == [plan(0)])
    }

    @Test func switchingHapticsOffMidPhaseSilencesTheHapticThatIsPlaying() {
        let (viewModel, haptics, settings) = makeWithSettings()
        viewModel.tick(now: at(3.5))
        let stopsBefore = haptics.stopCount
        viewModel.setHaptics(isOn: false)
        #expect(settings.settings.isHapticsOn == false)
        #expect(haptics.stopCount == stopsBefore + 1)
    }

    @Test func switchingHapticsOnMidPhaseSilencesNothingAndKeepsTheRestOfThePhaseQuiet() {
        let (viewModel, haptics, settings) = makeWithSettings(isHapticsOn: false)
        viewModel.tick(now: at(3.5))
        let stopsBefore = haptics.stopCount
        viewModel.setHaptics(isOn: true)
        #expect(settings.settings.isHapticsOn)
        #expect(haptics.stopCount == stopsBefore)
        viewModel.tick(now: at(3 + 3.9))
        #expect(haptics.played.isEmpty)
    }

    @Test func switchingHapticsBackOnMidSessionPlaysTheNextPhaseOnly() {
        let (viewModel, haptics, settings) = makeWithSettings(isHapticsOn: false)
        viewModel.tick(now: at(3.5))
        settings.setHaptics(isOn: true)
        viewModel.tick(now: at(3 + 3.9))
        #expect(haptics.played.isEmpty)
        viewModel.tick(now: at(3 + 4.5))
        #expect(haptics.played == [plan(1)])
    }

    @Test func changingSettingsDoesNotPauseTheSession() {
        let (viewModel, _, settings) = makeWithSettings()
        viewModel.tick(now: at(5))
        settings.setHaptics(isOn: false)
        settings.setSound(isOn: false)
        settings.setSound(.pulse)
        viewModel.tick(now: at(6))
        #expect(viewModel.isPaused == false)
        #expect(viewModel.stage == .breathing)
    }

    @Test func nothingPlaysAfterStop() {
        let (viewModel, haptics) = makeWithHaptics()
        viewModel.tick(now: at(8))
        viewModel.stop(now: at(8))
        viewModel.tick(now: at(30))
        #expect(haptics.played == [plan(0), plan(1)])
        #expect(haptics.stopCount >= 1)
    }

    @Test func stoppingAcrossAPhaseStartPlaysNothingForIt() {
        let (viewModel, haptics) = makeWithHaptics()
        viewModel.stop(now: at(3.5))
        #expect(haptics.played.isEmpty)
        #expect(haptics.stopCount >= 1)
    }

    @Test func nothingPlaysAfterTheSessionIsDone() {
        let (viewModel, haptics) = makeWithHaptics()
        for second in 1 ... 67 {
            viewModel.tick(now: at(Double(second)))
        }
        viewModel.tick(now: at(100))
        #expect(haptics.played.count == 16)
        #expect(haptics.stopCount >= 1)
    }

    @Test func leavingTheCoverStopsTheHapticEngine() {
        let (viewModel, haptics) = makeWithHaptics()
        viewModel.tick(now: at(8))
        viewModel.end()
        #expect(haptics.stopCount == 1)
    }
}

@MainActor
@Suite struct SessionViewModelHealthTests {
    private let origin = ContinuousClock.now

    private func makeSession(_ health: FakeHealthAccess) -> SessionViewModel {
        SessionViewModel(
            exercise: .box, requested: .seconds(60), screenAwake: StubAwake(), haptics: StubHaptics(),
            sounds: StubSounds(), settings: AppSettingsStore(store: InMemoryDocumentStore()),
            health: HealthRecording(access: health, now: { finish }), startedAt: origin
        )
    }

    private let finish = Date(timeIntervalSince1970: 2_000_000)

    @Test func aCompletedSessionWritesMindfulMinutes() async {
        let health = FakeHealthAccess(state: .allowed)
        let viewModel = makeSession(health)
        viewModel.tick(now: origin.advanced(by: .seconds(500)))
        #expect(viewModel.stage == .completed)
        await viewModel.healthWrite?.value
        #expect(health.saved.count == 1)
        #expect(health.saved == [MindfulSession(
            start: finish.addingTimeInterval(-(viewModel.totalLength / .seconds(1))), end: finish
        )])
    }

    @Test func aStoppedSessionWritesNothing() async {
        let health = FakeHealthAccess(state: .allowed)
        let viewModel = makeSession(health)
        viewModel.stop(now: origin.advanced(by: .seconds(10)))
        #expect(viewModel.stage == .stopped)
        await viewModel.healthWrite?.value
        #expect(health.saved.isEmpty)
    }
}

@MainActor private final class StubAwake: ScreenAwake { func setAwake(_: Bool) {} }
@MainActor private final class StubHaptics: HapticPlayer {
    func pulse() {}
    func play(_: [HapticEvent]) {}
    func stop() {}
}

@MainActor private final class StubSounds: SoundPlayer {
    func play(_: SoundID, events _: [SoundEvent]) {}
    func stop() {}
}

@MainActor
@Suite struct SessionBackgroundTests {
    private let origin = ContinuousClock.now
    private let wall = Date(timeIntervalSince1970: 2_000_000)

    private func at(_ seconds: Double) -> ContinuousClock.Instant {
        origin.advanced(by: .seconds(seconds))
    }

    private func make(isSoundOn: Bool = true) -> (SessionViewModel, RecordingSounds, RecordingActivity) {
        let sounds = RecordingSounds()
        let activity = RecordingActivity()
        let settings = AppSettingsStore(store: InMemoryDocumentStore())
        settings.setSound(isOn: isSoundOn)
        let viewModel = SessionViewModel(
            exercise: .box, requested: .seconds(64), screenAwake: FakeScreenAwake(), haptics: RecordingHaptics(),
            sounds: sounds, settings: settings, startedAt: origin, activity: activity, activityName: "Box",
            wallNow: { wall }
        )
        return (viewModel, sounds, activity)
    }

    @Test func soundOnKeepsTheAudioSessionAliveWhenTheSceneLeavesAndReleasesItOnReturn() {
        let (viewModel, sounds, _) = make()
        viewModel.sceneChanged(isActive: false, now: at(1))
        #expect(sounds.keepAliveStarts == 1)
        viewModel.sceneChanged(isActive: true, now: at(2))
        #expect(sounds.keepAliveStops == 1)
    }

    @Test func resumingWhileTheSceneIsAwayKeepsTheAppRunningAgain() {
        let (viewModel, sounds, _) = make()
        viewModel.tick(now: at(3))
        viewModel.sceneChanged(isActive: false, now: at(4))
        viewModel.pause(now: at(5))
        viewModel.resume(now: at(6))
        #expect(sounds.keepAliveStarts == 2)
    }

    @Test func resumingWithTheSceneActiveStartsNoKeepAlive() {
        let (viewModel, sounds, _) = make()
        viewModel.tick(now: at(3))
        viewModel.pause(now: at(5))
        viewModel.resume(now: at(6))
        #expect(sounds.keepAliveStarts == 0)
    }

    @Test func soundOffStartsNoKeepAlive() {
        let (viewModel, sounds, _) = make(isSoundOn: false)
        viewModel.sceneChanged(isActive: false, now: at(1))
        #expect(sounds.keepAliveStarts == 0)
    }

    @Test func aCueStillPlaysForAPhaseThatStartsInTheBackgroundWithSoundOn() {
        let (viewModel, sounds, _) = make()
        viewModel.tick(now: at(3))
        viewModel.sceneChanged(isActive: false, now: at(4))
        viewModel.tick(now: at(3 + 4))
        #expect(sounds.plays.count == 2)
    }

    @Test func theActivityStartsWithTheSessionAndEndsAtDone() {
        let (viewModel, _, activity) = make()
        viewModel.begin()
        #expect(activity.started.count == 1)
        #expect(activity.started.first?.name == "Box")
        #expect(activity.started.first?.state.isLeadIn == true)
        viewModel.tick(now: at(1000))
        #expect(activity.endCount == 0)
        #expect(activity.latest?.isCompleted == true)
        viewModel.end()
        #expect(activity.endCount == 1)
    }

    @Test func startAgainRunsTheSameSessionFromTheBeginningOnTheSameActivity() throws {
        let (viewModel, sounds, activity) = make()
        viewModel.begin()
        viewModel.tick(now: at(3))
        viewModel.sceneChanged(isActive: false, now: at(4))
        viewModel.tick(now: at(1000))
        viewModel.restart(now: at(1001))
        #expect(viewModel.stage == .leadIn)
        #expect(activity.started.count == 1)
        #expect(activity.latest?.isCompleted == false)
        #expect(sounds.keepAliveStarts == 2)
        viewModel.tick(now: at(1001 + 3))
        #expect(activity.latest?.phase == nil)
        viewModel.end()
    }

    @Test func theStartAgainButtonRestartsACompletedSessionOnly() throws {
        let (viewModel, _, _) = make()
        viewModel.begin()
        viewModel.tick(now: at(0))
        let handler = try #require(SessionRemote.handler)
        handler(.startAgain)
        #expect(viewModel.stage == .leadIn)
        viewModel.tick(now: at(1000))
        handler(.startAgain)
        #expect(viewModel.stage == .leadIn)
        viewModel.end()
        #expect(SessionRemote.handler == nil)
    }

    @Test func theDoneButtonOfTheActivityEndsItAndClosesACompletedSessionOnly() throws {
        let (viewModel, _, activity) = make()
        viewModel.begin()
        viewModel.tick(now: at(0))
        let handler = try #require(SessionRemote.handler)
        handler(.done)
        #expect(!viewModel.isDismissed)
        #expect(activity.endCount == 0)
        viewModel.tick(now: at(1000))
        handler(.done)
        #expect(viewModel.isDismissed)
        #expect(activity.endCount == 1)
    }

    @Test func offScreenTheActivityDropsThePhaseAndAsksForNoMoreUpdatesAlsoWithSoundOn() {
        let (viewModel, _, activity) = make()
        viewModel.begin()
        viewModel.tick(now: at(3))
        viewModel.sceneChanged(isActive: false, now: at(4))
        #expect(activity.latest?.phase == nil)
        let count = activity.updates.count
        viewModel.tick(now: at(3 + 4))
        viewModel.tick(now: at(3 + 8))
        #expect(activity.updates.count == count)
        viewModel.sceneChanged(isActive: true, now: at(3 + 9))
        #expect(activity.latest?.phase == .exhale)
        viewModel.end()
    }

    @Test func theActivityEndsAtStop() {
        let (viewModel, _, activity) = make()
        viewModel.begin()
        viewModel.stop(now: at(5))
        #expect(activity.endCount == 1)
    }

    @Test func theActivityFollowsPhaseChangesPauseAndResume() {
        let (viewModel, _, activity) = make()
        viewModel.begin()
        viewModel.tick(now: at(3))
        #expect(activity.latest?.phase == .inhale)
        viewModel.tick(now: at(3 + 4))
        #expect(activity.latest?.phase == .hold)
        viewModel.pause(now: at(3 + 5))
        #expect(activity.latest?.isPaused == true)
        viewModel.resume(now: at(3 + 50))
        #expect(activity.latest?.isPaused == false)
    }

    @Test func theActivityIsNotUpdatedWhenNothingChanged() {
        let (viewModel, _, activity) = make()
        viewModel.begin()
        viewModel.tick(now: at(3))
        let count = activity.updates.count
        viewModel.tick(now: at(3.5))
        viewModel.tick(now: at(3.6))
        #expect(activity.updates.count == count)
    }

    @Test func withSoundOffTheBackgroundActivityDropsThePhaseAndItComesBackOnReturn() {
        let (viewModel, _, activity) = make(isSoundOn: false)
        viewModel.begin()
        viewModel.tick(now: at(3))
        viewModel.sceneChanged(isActive: false, now: at(4))
        #expect(activity.latest?.phase == nil)
        #expect(activity.latest?.isLeadIn == false)
        viewModel.sceneChanged(isActive: true, now: at(3 + 4))
        #expect(activity.latest?.phase == .hold)
    }

    @Test func anAudioInterruptionPausesTheSessionAndTheActivityShowsIt() async {
        let (viewModel, sounds, activity) = make()
        viewModel.begin()
        viewModel.run(ticker: IdleTicker())
        // The interruption stamps the real clock, so the last tick is a moment after the start.
        viewModel.tick(now: at(0))
        for _ in 0 ..< 50 where !sounds.isListening { await Task.yield() }
        sounds.interrupt()
        for _ in 0 ..< 20 where !viewModel.isPaused { await Task.yield() }
        #expect(viewModel.isPaused)
        #expect(activity.latest?.isPaused == true)
        viewModel.end()
    }

    @Test func theLiveActivityButtonsPauseResumeAndFinishTheSession() throws {
        let (viewModel, _, _) = make()
        viewModel.begin()
        viewModel.tick(now: at(0))
        let handler = try #require(SessionRemote.handler)
        handler(.pauseOrResume)
        #expect(viewModel.isPaused)
        handler(.pauseOrResume)
        #expect(!viewModel.isPaused)
        handler(.finish)
        #expect(viewModel.stage == .stopped)
        #expect(SessionRemote.handler == nil)
    }

    @Test func theActivityEndsWhenTheSessionViewGoesAway() {
        let (viewModel, _, activity) = make()
        viewModel.begin()
        viewModel.end()
        #expect(activity.endCount == 1)
    }
}

@MainActor
@Suite struct SessionVoiceTests {
    private let origin = ContinuousClock.now

    private func at(_ seconds: Double) -> ContinuousClock.Instant {
        origin.advanced(by: .seconds(seconds))
    }

    private func make(
        isVoiceOn: Bool = true, isSoundOn: Bool = false
    ) -> (SessionViewModel, RecordingSounds, RecordingHaptics) {
        let sounds = RecordingSounds()
        let haptics = RecordingHaptics()
        let settings = AppSettingsStore(store: InMemoryDocumentStore())
        settings.setSound(isOn: isSoundOn)
        settings.setVoice(isOn: isVoiceOn)
        let viewModel = SessionViewModel(
            exercise: .box, requested: .seconds(64), screenAwake: FakeScreenAwake(), haptics: haptics,
            sounds: sounds, settings: settings, startedAt: origin
        )
        return (viewModel, sounds, haptics)
    }

    private func run(_ viewModel: SessionViewModel, to lastSecond: Int) {
        for second in 1 ... lastSecond {
            viewModel.tick(now: at(Double(second)))
        }
    }

    @Test func theLeadInSaysNothing() {
        let (viewModel, sounds, _) = make()
        viewModel.begin()
        viewModel.tick(now: at(1))
        viewModel.tick(now: at(2.9))
        #expect(sounds.spoken.isEmpty)
        viewModel.end()
    }

    @Test func eachPhaseStartSaysItsName() {
        let (viewModel, sounds, _) = make()
        run(viewModel, to: 18)
        #expect(sounds.spoken == [.inhale, .hold, .exhale, .hold])
        #expect(sounds.plays.isEmpty)
    }

    @Test func withSoundOnAPhaseStartHasBothTheToneAndTheVoice() {
        let (viewModel, sounds, _) = make(isSoundOn: true)
        viewModel.tick(now: at(3.5))
        #expect(sounds.cues == [[.inhale]])
        #expect(sounds.spoken == [.inhale])
    }

    @Test func withTheVoiceOffNothingIsSaid() {
        let (viewModel, sounds, _) = make(isVoiceOn: false, isSoundOn: true)
        run(viewModel, to: 67)
        #expect(sounds.spoken.isEmpty)
        #expect(sounds.finished.isEmpty)
    }

    @Test func aGapThatCrossesSeveralPhasesSaysTheLastOneOnly() {
        let (viewModel, sounds, _) = make()
        viewModel.tick(now: at(3 + 8.5))
        #expect(sounds.spoken == [.exhale])
    }

    @Test func completionSaysItOnceAndIsNotCutByTheEndOfTheSession() {
        let (viewModel, sounds, _) = make()
        run(viewModel, to: 68)
        #expect(viewModel.stage == .completed)
        #expect(sounds.finished == [.complete])
        #expect(sounds.stopCount == 0)
    }

    @Test func doneSilencesTheClosingPhrase() {
        let (viewModel, sounds, _) = make()
        run(viewModel, to: 68)
        viewModel.end()
        #expect(sounds.finished == [.complete])
        #expect(sounds.stopCount == 1)
    }

    @Test func aSessionThatRanOutWhileAwayIsNotAnnounced() {
        let (viewModel, sounds, _) = make()
        viewModel.tick(now: at(3.5))
        viewModel.sceneChanged(isActive: false, now: at(4))
        viewModel.sceneChanged(isActive: true, now: at(1000))
        #expect(viewModel.stage == .completed)
        #expect(sounds.finished.isEmpty)
    }

    @Test func stopSaysNothingMore() {
        let (viewModel, sounds, _) = make()
        viewModel.tick(now: at(8))
        viewModel.stop(now: at(8))
        #expect(sounds.finished.isEmpty)
        #expect(sounds.stopCount == 1)
    }

    @Test func resumeDoesNotSayTheRunningPhaseAgain() {
        let (viewModel, sounds, _) = make()
        viewModel.tick(now: at(3.5))
        viewModel.pause(now: at(5))
        viewModel.resume(now: at(6))
        viewModel.tick(now: at(6.5))
        #expect(sounds.spoken == [.inhale])
    }

    @Test func theVoiceAloneKeepsTheAppRunningInTheBackground() {
        let (viewModel, sounds, haptics) = make()
        viewModel.tick(now: at(3))
        viewModel.sceneChanged(isActive: false, now: at(4))
        #expect(sounds.keepAliveStarts == 1)
        let before = haptics.played.count
        viewModel.tick(now: at(3 + 4))
        #expect(sounds.spoken == [.inhale, .hold])
        #expect(haptics.played.count == before)
        #expect(haptics.pulseCount == 1)
        viewModel.pause(now: at(8))
        viewModel.resume(now: at(9))
        #expect(sounds.keepAliveStarts == 2)
    }
}
