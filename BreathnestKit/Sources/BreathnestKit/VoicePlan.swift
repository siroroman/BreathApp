/// What the voice says: the name of the Phase that starts, or that the Session is complete (#251). Each has one
/// recording per language.
public enum VoiceCue: String, Sendable, CaseIterable {
    case inhale
    case hold
    case exhale
    case rest
    case complete

    /// The Voice plan: what `transition` asks the voice to say. The end of the Lead-in says nothing.
    public init?(for transition: SessionEngine.Transition) {
        switch transition {
        case .phaseStarted(.inhale): self = .inhale
        case .phaseStarted(.hold): self = .hold
        case .phaseStarted(.exhale): self = .exhale
        case .phaseStarted(.rest): self = .rest
        case .completed: self = .complete
        case .leadInEnded: return nil
        }
    }
}
