import BreathnestKit
import Observation

/// The last Session that started, as the Quick Start card needs it.
@MainActor
@Observable
final class LastSessionStore {
    private(set) var quickStart: QuickStart
    /// What was saved: the ID may be one of a custom Exercise, which `quickStart` knows nothing about.
    private(set) var last: LastSession
    @ObservationIgnored private let document: SavedDocument<LastSession>

    init(store: any DocumentStore) {
        document = SavedDocument(store: store)
        quickStart = document.value.quickStart
        last = document.value
    }

    /// Called when a Session starts, whether or not it later completes.
    func record(exercise: Exercise, requested: Duration) {
        document.update(LastSession(exerciseID: exercise.id, requested: requested))
        quickStart = document.value.quickStart
        last = document.value
    }
}
