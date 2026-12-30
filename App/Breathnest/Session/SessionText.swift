import BreathnestKit
import Foundation

/// The text of the Session screens, built from the String Catalog. The ViewModel holds none of it (ADR 0002).
enum SessionText {
    /// Time left as `m:ss`, rounded up so the display never shows 0:00 while time is left.
    static func remaining(_ duration: Duration) -> String {
        let total = Int((duration / .seconds(1)).rounded(.up))
        return "\(total / 60):" + String(format: "%02d", total % 60)
    }

    /// `Box breathing · 19 Cycles · 5:04`.
    static func summary(of exercise: Exercise, custom: CustomExerciseRecord? = nil, length: SessionLength) -> String {
        let cycles = length.cycleCount
        let total = ExerciseText.clock(length.totalLength)
        return String(
            localized: "session.summary \(ExerciseText.name(of: exercise, custom: custom)) \(cycles) \(total)"
        )
    }

    /// What VoiceOver says for `announcement`; `name` is the Exercise's name.
    static func announcement(_ announcement: SessionAnnouncement, name: String) -> String {
        switch announcement {
        case .starting: String(localized: "session.announcement.starting \(name)")
        case .phase(.inhale): String(localized: "phase.inhale")
        case .phase(.hold): String(localized: "phase.hold")
        case .phase(.exhale): String(localized: "phase.exhale")
        case .phase(.rest): String(localized: "phase.rest")
        case .paused: String(localized: "session.paused")
        case .completed: String(localized: "session.complete")
        }
    }
}
