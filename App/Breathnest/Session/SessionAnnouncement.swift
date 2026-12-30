import BreathnestKit

/// What a Session says to VoiceOver. It holds no text: the adapter words it (ADR 0002).
enum SessionAnnouncement: Equatable {
    /// Once at Start.
    case starting
    /// The Phase that begins.
    case phase(PhaseKind)
    /// The Session paused itself. A tap on Pause is not announced.
    case paused
    case completed
}

@MainActor
protocol SessionAnnouncer {
    func announce(_ announcement: SessionAnnouncement)
}
