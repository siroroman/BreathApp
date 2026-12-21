/// What the voice says: "get ready" at the start of the Lead-in, the name of the Phase that starts, and a closing
/// phrase when the Session is complete (#251). Each has one recording per language.
public enum VoiceCue: String, Sendable, CaseIterable {
    case getReady = "get-ready"
    case inhale
    case hold
    case exhale
    case complete

    /// The Voice plan: what `transition` asks the voice to say. A rest says nothing, like its Sound plan, and neither
    /// does the end of the Lead-in. The start of the Lead-in is no transition: the Session says `getReady` itself.
    public init?(for transition: SessionEngine.Transition) {
        switch transition {
        case .phaseStarted(.inhale): self = .inhale
        case .phaseStarted(.hold): self = .hold
        case .phaseStarted(.exhale): self = .exhale
        case .completed: self = .complete
        case .phaseStarted(.rest), .leadInEnded: return nil
        }
    }
}
