import Testing

@testable import BreathnestKit

@MainActor
private final class SilentSounds: SoundPlayer {
    private(set) var stopCount = 0
    func play(_: SoundID, events _: [SoundEvent]) {}
    func stop() {
        stopCount += 1
    }
}

@MainActor
@Suite struct SeamsTests {
    @Test func aSoundPlayerNeedsNoKeepAliveOrInterruptionsOfItsOwn() async {
        let sounds = SilentSounds()
        sounds.startKeepAlive()
        sounds.stopKeepAlive()
        var count = 0
        for await _ in sounds.interruptions() { count += 1 }
        #expect(count == 0)
    }

    @Test func aSoundPlayerWithoutAVoiceSaysNothingAndStopsWhenTheSessionFinishes() {
        let sounds = SilentSounds()
        sounds.speak(.inhale)
        #expect(sounds.stopCount == 0)
        sounds.finish(with: .complete)
        #expect(sounds.stopCount == 1)
    }
}
