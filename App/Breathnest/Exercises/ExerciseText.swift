import BreathnestKit
import Foundation

/// The text of the Exercises screens, built from the String Catalog and the Kit's numbers. The ViewModels hold
/// none of it (ADR 0002). Functions that format numbers take the locale so a test can name it.
enum ExerciseText {
    /// A custom Exercise shows the name the user typed, as it is (ADR 0002); a built-in one is looked up by ID.
    static func name(of exercise: Exercise, custom: CustomExerciseRecord? = nil) -> String {
        if let custom { return custom.name }
        return Bundle.main.localizedString(forKey: "exercise.\(exercise.id).name", value: nil, table: nil)
    }

    static func description(of exercise: Exercise, custom: CustomExerciseRecord? = nil) -> String {
        if let custom { return custom.description }
        return Bundle.main.localizedString(forKey: "exercise.\(exercise.id).description", value: nil, table: nil)
    }

    static func phaseName(_ kind: PhaseKind) -> String {
        switch kind {
        case .inhale: String(localized: "phase.inhale")
        case .hold: String(localized: "phase.hold")
        case .exhale: String(localized: "phase.exhale")
        case .rest: String(localized: "phase.rest")
        }
    }

    /// The Pattern as plain numbers: `4 · 7 · 8`.
    static func patternNumbers(_ pattern: Pattern, locale: Locale = .current) -> String {
        pattern.phases.map { seconds($0.duration, locale: locale) }.joined(separator: separator)
    }

    /// The Pattern with Phase names: `Inhale 4 · Hold 7 · Exhale 8`.
    static func patternWithNames(_ pattern: Pattern, locale: Locale = .current) -> String {
        pattern.phases.map { phase in
            let name = phaseName(phase.kind)
            let number = seconds(phase.duration, locale: locale)
            return String(localized: "detail.pattern.phase \(name) \(number)")
        }.joined(separator: separator)
    }

    /// The VoiceOver label of the Edit button: `Edit Evening calm`.
    static func editLabel(name: String) -> String {
        String(localized: "detail.edit.a11y \(name)")
    }

    /// The VoiceOver label of the Delete button: `Delete Evening calm`.
    static func deleteLabel(name: String) -> String {
        String(localized: "detail.delete.a11y \(name)")
    }

    /// The VoiceOver hint of a row.
    static var rowHint: String {
        String(localized: "exercises.row.hint")
    }

    /// What VoiceOver reads for a row: `Box breathing, inhale 4 seconds, hold 4 seconds, ...`.
    static func spokenRow(of exercise: Exercise, custom: CustomExerciseRecord? = nil,
                          locale: Locale = .current) -> String
    {
        let phases = exercise.pattern.phases.map { phase in
            let spoken = spokenSeconds(phase.duration, locale: locale)
            return switch phase.kind {
            case .inhale: String(localized: "a11y.phase.inhale \(spoken)")
            case .hold: String(localized: "a11y.phase.hold \(spoken)")
            case .exhale: String(localized: "a11y.phase.exhale \(spoken)")
            case .rest: String(localized: "a11y.phase.rest \(spoken)")
            }
        }
        return ([name(of: exercise, custom: custom)] + phases).joined(separator: ", ")
    }

    /// `m:ss`, the form the result line and the 4-7-8 chips use.
    static func clock(_ duration: Duration) -> String {
        let total = Int((duration / .seconds(1)).rounded())
        return "\(total / 60):" + String(format: "%02d", total % 60)
    }

    /// A Duration option as a chip or the Duration value: `5 min`, or `1:15` when the Exercise has options that
    /// are not whole minutes.
    static func option(_ duration: Duration, wholeMinutes: Bool) -> String {
        if wholeMinutes {
            let minutes = Int((duration / .seconds(60)).rounded())
            return String(localized: "duration.minutes \(minutes)")
        }
        return clock(duration)
    }

    static func soundName(_ id: SoundID) -> String {
        Bundle.main.localizedString(forKey: "sound.\(id.rawValue).name", value: nil, table: nil)
    }

    static func hapticsState(isOn: Bool) -> String {
        isOn ? String(localized: "haptics.on") : String(localized: "haptics.off")
    }

    /// The Quick Start length and Haptics state: `5 min · Haptics on`. A length that is not whole minutes reads as
    /// `1:15`, like the chips.
    static func quickStartSummary(requested: Duration, isHapticsOn: Bool) -> String {
        let wholeMinutes = requested.components.seconds % 60 == 0 && requested.components.attoseconds == 0
        return [option(requested, wholeMinutes: wholeMinutes), hapticsState(isOn: isHapticsOn)]
            .joined(separator: separator)
    }

    /// What VoiceOver reads for the text of the card: `Box breathing, 5 minutes, Haptics on`.
    static func spokenQuickStart(
        exercise: Exercise, custom: CustomExerciseRecord? = nil, requested: Duration, isHapticsOn: Bool,
        locale: Locale = .current
    ) -> String {
        [name(of: exercise, custom: custom), spokenLength(requested, locale: locale), hapticsState(isOn: isHapticsOn)]
            .joined(separator: ", ")
    }

    static func spokenSeconds(_ duration: Duration, locale: Locale = .current) -> String {
        Measurement(value: duration / .seconds(1), unit: UnitDuration.seconds)
            .formatted(.measurement(width: .wide, usage: .asProvided).locale(locale))
    }

    /// `5 minutes`, `1 minute, 15 seconds`.
    static func spokenLength(_ duration: Duration, locale: Locale = .current) -> String {
        duration.formatted(.units(allowed: [.minutes, .seconds], width: .wide).locale(locale))
    }

    private static let separator = " · "

    private static func seconds(_ duration: Duration, locale: Locale) -> String {
        (duration / .seconds(1)).formatted(.number.precision(.fractionLength(0 ... 1)).locale(locale))
    }
}
