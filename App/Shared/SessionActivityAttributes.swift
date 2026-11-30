import ActivityKit
import BreathnestKit

/// The Live Activity of a Session (ADR 0004). This file is in the app and in the `BreathnestLiveActivity`
/// extension: both must see the same type. The dynamic state is the Kit's `SessionActivityState`.
struct SessionActivityAttributes: ActivityAttributes {
    typealias ContentState = SessionActivityState

    /// The text of the Exercise, looked up by the app when the Session starts.
    let exerciseName: String
    /// The Pattern of one Cycle, for the progress ring: the kind and the seconds of each Phase.
    let phaseKinds: [PhaseKind]
    let phaseSeconds: [Double]

    /// The ring of the Session screen, laid out again from the two lists; nil if they do not make a Pattern.
    var ring: ProgressRing? {
        let phases = zip(phaseKinds, phaseSeconds).map { Phase(kind: $0, duration: .seconds($1)) }
        return Pattern(phases: phases).map(ProgressRing.init(pattern:))
    }
}
