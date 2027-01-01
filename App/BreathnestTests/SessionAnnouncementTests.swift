import BreathnestKit
import BreathnestKitTesting
import Testing

@testable import Breathnest

@MainActor private final class RecordingAnnouncer: SessionAnnouncer {
    private(set) var announced: [SessionAnnouncement] = []
    func announce(_ announcement: SessionAnnouncement) {
        announced.append(announcement)
    }
}

@MainActor private final class SilentAwake: ScreenAwake { func setAwake(_: Bool) {} }
@MainActor private final class SilentHaptics: HapticPlayer {
    func play(_: [HapticEvent]) {}
    func stop() {}
}

@MainActor private final class InterruptibleSounds: SoundPlayer {
    func play(_: SoundID, events _: [SoundEvent]) {}
    func stop() {}
    private var continuation: AsyncStream<Void>.Continuation?
    func interruptions() -> AsyncStream<Void> {
        AsyncStream { continuation = $0 }
    }

    var isListening: Bool { continuation != nil }
    func interrupt() {
        continuation?.yield()
    }
}

private struct NoTicks: Ticker {
    func ticks() -> AsyncStream<ContinuousClock.Instant> { AsyncStream { _ in } }
}

/// What a Session says to VoiceOver (#33).
@MainActor
@Suite struct SessionAnnouncementTests {
    private let origin = ContinuousClock.now

    private func at(_ seconds: Double) -> ContinuousClock.Instant {
        origin.advanced(by: .seconds(seconds))
    }

    private func make(isVoiceOn: Bool = false) -> (SessionViewModel, RecordingAnnouncer, InterruptibleSounds) {
        let announcer = RecordingAnnouncer()
        let sounds = InterruptibleSounds()
        let settings = AppSettingsStore(store: InMemoryDocumentStore())
        settings.setVoice(isOn: isVoiceOn)
        let viewModel = SessionViewModel(
            exercise: .box, requested: .seconds(64), screenAwake: SilentAwake(), haptics: SilentHaptics(),
            sounds: sounds, settings: settings, startedAt: origin, announcer: announcer
        )
        return (viewModel, announcer, sounds)
    }

    @Test func startIsAnnouncedOnce() {
        let (viewModel, announcer, _) = make()
        viewModel.begin()
        viewModel.begin()
        #expect(announcer.announced == [.starting])
    }

    @Test func eachPhaseIsAnnouncedAtItsStart() {
        let (viewModel, announcer, _) = make()
        viewModel.tick(now: at(3))
        viewModel.tick(now: at(5))
        viewModel.tick(now: at(7))
        #expect(announcer.announced == [.phase(.inhale), .phase(.hold)])
    }

    @Test func aLongGapAnnouncesOnlyTheLastPhase() {
        let (viewModel, announcer, _) = make()
        viewModel.tick(now: at(11.5))
        #expect(announcer.announced == [.phase(.exhale)])
    }

    @Test func completionIsAnnounced() {
        let (viewModel, announcer, _) = make()
        viewModel.tick(now: at(67))
        #expect(announcer.announced == [.completed])
    }

    @Test func theVoiceSaysPhasesAndCompletionSoVoiceOverDoesNot() {
        let (viewModel, announcer, _) = make(isVoiceOn: true)
        viewModel.begin()
        viewModel.tick(now: at(3))
        viewModel.tick(now: at(67))
        #expect(announcer.announced == [.starting])
    }

    @Test func nothingIsAnnouncedForPhasesCrossedOffScreen() {
        let (viewModel, announcer, _) = make()
        viewModel.sceneChanged(isActive: false, now: at(1))
        viewModel.tick(now: at(3))
        viewModel.sceneChanged(isActive: true, now: at(12))
        #expect(announcer.announced == [])
    }

    @Test func pauseByTheUserIsNotAnnounced() {
        let (viewModel, announcer, _) = make()
        viewModel.pause(now: at(1))
        #expect(announcer.announced == [])
    }

    @Test func autoPauseIsAnnounced() async {
        let (viewModel, announcer, sounds) = make()
        viewModel.run(ticker: NoTicks())
        while !sounds.isListening {
            await Task.yield()
        }
        sounds.interrupt()
        while !viewModel.isPaused {
            await Task.yield()
        }
        #expect(announcer.announced == [.paused])
    }
}
