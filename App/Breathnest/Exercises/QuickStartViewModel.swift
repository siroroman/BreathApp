import BreathnestKit
import Observation

/// The Quick Start card: the Exercise and length of the last Session that started, and the Haptics setting now.
/// Holds no text (ADR 0002): the view builds it from the catalog.
@MainActor
@Observable
final class QuickStartViewModel {
    @ObservationIgnored private let settings: AppSettingsStore
    @ObservationIgnored private let lastSession: LastSessionStore
    @ObservationIgnored private let customExercises: CustomExercisesViewModel

    init(settings: AppSettingsStore, lastSession: LastSessionStore, customExercises: CustomExercisesViewModel) {
        self.settings = settings
        self.lastSession = lastSession
        self.customExercises = customExercises
    }

    /// The saved custom Exercise the last Session used, read live so an edit shows at once. `nil` for a built-in
    /// Exercise and for a custom one that was deleted (ADR 0003, F5: the card then offers Box breathing at 5 min).
    var custom: CustomExerciseRecord? { customExercises.record(withID: lastSession.last.exerciseID) }
    var exercise: Exercise { custom?.exercise ?? lastSession.quickStart.exercise }
    var requested: Duration { custom == nil ? lastSession.quickStart.requested : lastSession.last.requested }
    var isHapticsOn: Bool { settings.settings.isHapticsOn }

    /// Start begins the Session with this choice, so it counts as the last Session again.
    func started() {
        lastSession.record(exercise: exercise, requested: requested)
    }
}
