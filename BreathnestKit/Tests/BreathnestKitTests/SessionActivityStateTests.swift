import Foundation
import Testing

@testable import BreathnestKit

@Suite struct SessionActivityStateTests {
    private let wall = Date(timeIntervalSince1970: 1_000_000)
    private let origin = ContinuousClock.now

    private func engine() -> SessionEngine {
        SessionEngine(exercise: .box, requested: .seconds(64), startingAt: origin)
    }

    @Test func runningEndsWhenTheSessionEnds() throws {
        var engine = engine()
        _ = engine.advance(to: origin.advanced(by: .seconds(3 + 10)))
        let state = SessionActivityState(snapshot: engine.snapshot, total: .seconds(64), now: wall, showsPhase: true)
        #expect(state.isPaused == false)
        #expect(state.phase == .exhale)
        #expect(state.phaseIndex == 2)
        #expect(state.endsAt == wall.addingTimeInterval(54))
        #expect(state.startsAt == wall.addingTimeInterval(-10))
        #expect(state.timeLeft == 54)
    }

    @Test func theLeadInHasNoPhaseAndTheSessionEndsAfterIt() {
        let engine = engine()
        let state = SessionActivityState(snapshot: engine.snapshot, total: .seconds(64), now: wall, showsPhase: true)
        #expect(state.phase == nil)
        #expect(state.isLeadIn)
        #expect(state.endsAt == wall.addingTimeInterval(3 + 64))
    }

    @Test func pausedKeepsTheTimeLeftAndNoRunningInterval() {
        var engine = engine()
        _ = engine.advance(to: origin.advanced(by: .seconds(3 + 10)))
        _ = engine.pause(at: origin.advanced(by: .seconds(3 + 10)))
        let state = SessionActivityState(snapshot: engine.snapshot, total: .seconds(64), now: wall, showsPhase: true)
        #expect(state.isPaused)
        #expect(state.timeLeft == 54)
        #expect(state.phase == .exhale)
    }

    @Test func aHiddenPhaseIsLeftOut() {
        var engine = engine()
        _ = engine.advance(to: origin.advanced(by: .seconds(3 + 10)))
        let state = SessionActivityState(snapshot: engine.snapshot, total: .seconds(64), now: wall, showsPhase: false)
        #expect(state.phase == nil)
        #expect(state.phaseIndex == nil)
        #expect(state.isLeadIn == false)
    }

    @Test func aCompletedSessionSaysSo() {
        var engine = engine()
        _ = engine.advance(to: origin.advanced(by: .seconds(3 + 100)))
        let state = SessionActivityState(snapshot: engine.snapshot, total: .seconds(64), now: wall, showsPhase: true)
        #expect(state.isCompleted)
        #expect(state.timeLeft == 0)
    }

    @Test func aLeadInTheAppCannotFollowIsLeftToTheCountdown() {
        let state = SessionActivityState(
            snapshot: engine().snapshot, total: .seconds(64), now: wall, showsPhase: false
        )
        #expect(state.isLeadIn == false)
        #expect(state.isCompleted == false)
    }

    @Test func itSurvivesAnEncodeAndDecode() throws {
        var engine = engine()
        _ = engine.advance(to: origin.advanced(by: .seconds(3 + 5)))
        let state = SessionActivityState(snapshot: engine.snapshot, total: .seconds(64), now: wall, showsPhase: true)
        let decoded = try JSONDecoder().decode(SessionActivityState.self, from: JSONEncoder().encode(state))
        #expect(decoded == state)
    }
}
