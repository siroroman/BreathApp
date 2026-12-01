import Testing

@testable import BreathnestKit

@MainActor
private struct SilentSounds: SoundPlayer {
    func play(_: SoundID, events _: [SoundEvent]) {}
    func stop() {}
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
}
