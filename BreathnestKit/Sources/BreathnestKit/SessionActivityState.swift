import Foundation

/// What the Live Activity of a Session shows (ADR 0004). It is built from the engine's snapshot and the wall
/// clock, and carries dates, not a ticking value: the system draws the countdown and the progress bar from
/// `startsAt` and `endsAt` while the app is suspended. It holds no text, the extension looks the words up.
public struct SessionActivityState: Codable, Hashable, Sendable {
    /// The Phase to show; nil in the Lead-in, or when the app cannot keep it current (Sound off, in the background).
    public let phase: PhaseKind?
    /// Where the Session is in its Pattern, for the progress ring; nil with `phase`. The fraction is as it was when
    /// this state was made: nothing updates it until the next Phase, so the ring shows whole Phases.
    public let phaseIndex: Int?
    public let fractionOfPhase: Double
    public let isLeadIn: Bool
    public let isPaused: Bool
    /// The Session ran to its end: the activity stays and offers to start it again.
    public let isCompleted: Bool
    /// When the breathing part starts, or would have started: the start of the progress interval.
    public let startsAt: Date
    /// When the Session ends, if it runs on from `now`.
    public let endsAt: Date
    /// The time left in the Session, in seconds, as it was when this state was made. Shown while paused.
    public let timeLeft: TimeInterval
    /// The length of the breathing part, in seconds.
    public let total: TimeInterval

    /// `total` is the length of the Session, the Lead-in not counted. `showsPhase` false drops the Phase.
    public init(snapshot: SessionEngine.Snapshot, total: Duration, now: Date, showsPhase: Bool) {
        let left = snapshot.timeLeft.seconds
        let leadIn = snapshot.leadInLeft.seconds
        self.total = total.seconds
        timeLeft = left
        isLeadIn = showsPhase && snapshot.phase == nil && leadIn > 0
        isPaused = snapshot.state == .paused
        isCompleted = snapshot.state == .completed
        phase = showsPhase ? snapshot.phase?.kind : nil
        phaseIndex = showsPhase ? snapshot.phaseIndex : nil
        fractionOfPhase = showsPhase ? snapshot.fractionOfPhase : 0
        endsAt = now.addingTimeInterval(leadIn + left)
        startsAt = endsAt.addingTimeInterval(-total.seconds)
    }
}

private extension Duration {
    var seconds: TimeInterval { Double(components.seconds) + Double(components.attoseconds) / 1e18 }
}
