import Testing

@testable import BreathnestKit

@Suite struct VoicePlanTests {
    @Test(arguments: [
        (PhaseKind.inhale, VoiceCue.inhale), (.hold, .hold), (.exhale, .exhale), (.rest, .rest),
    ])
    func aPhaseStartSaysItsPhase(_ kind: PhaseKind, _ cue: VoiceCue) {
        #expect(VoiceCue(for: .phaseStarted(kind)) == cue)
    }

    @Test func completionSaysThatTheSessionIsComplete() {
        #expect(VoiceCue(for: .completed) == .complete)
    }

    @Test func theEndOfTheLeadInSaysNothing() {
        #expect(VoiceCue(for: .leadInEnded) == nil)
    }
}
