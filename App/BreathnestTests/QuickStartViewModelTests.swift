import BreathnestKit
import BreathnestKitTesting
import Foundation
import Testing

@testable import Breathnest

@MainActor
@Suite struct QuickStartViewModelTests {
    private func makeViewModel(
        custom: CustomExercisesViewModel = CustomExercisesViewModel(
            store: CustomExerciseStore(backing: InMemoryDocumentStore())
        )
    ) -> (QuickStartViewModel, AppSettingsStore, LastSessionStore) {
        let settings = AppSettingsStore(store: InMemoryDocumentStore())
        let lastSession = LastSessionStore(store: InMemoryDocumentStore())
        return (
            QuickStartViewModel(settings: settings, lastSession: lastSession, customExercises: custom),
            settings, lastSession
        )
    }

    private func record(_ name: String, inhale: Int = 3) -> CustomExerciseRecord {
        CustomExerciseRecord(
            name: name, icon: .sun, description: "", inhale: inhale, holdAfterInhale: 0, exhale: 5,
            holdAfterExhale: 0
        )!
    }

    @Test func aCustomExerciseThatStartedIsOfferedAgain() {
        let custom = CustomExercisesViewModel(store: CustomExerciseStore(backing: InMemoryDocumentStore()))
        let saved = record("Calm")
        custom.add(saved)
        let (viewModel, _, lastSession) = makeViewModel(custom: custom)
        lastSession.record(exercise: saved.exercise, requested: .seconds(120))
        #expect(viewModel.exercise == saved.exercise)
        #expect(viewModel.custom == saved)
        #expect(viewModel.requested == .seconds(120))
    }

    @Test func afterAnEditQuickStartUsesTheNewValues() throws {
        let custom = CustomExercisesViewModel(store: CustomExerciseStore(backing: InMemoryDocumentStore()))
        let saved = record("Calm")
        custom.add(saved)
        let (viewModel, _, lastSession) = makeViewModel(custom: custom)
        lastSession.record(exercise: saved.exercise, requested: .seconds(120))
        let edited = try #require(CustomExerciseRecord(
            id: saved.id, name: "Calmer", icon: .moon, description: "", inhale: 6, holdAfterInhale: 0, exhale: 6,
            holdAfterExhale: 0
        ))
        custom.update(edited)
        #expect(viewModel.exercise == edited.exercise)
        #expect(viewModel.custom?.name == "Calmer")
        #expect(viewModel.requested == .seconds(120))
    }

    @Test func afterADeleteQuickStartFallsBackToBoxBreathing() {
        let custom = CustomExercisesViewModel(store: CustomExerciseStore(backing: InMemoryDocumentStore()))
        let saved = record("Calm")
        custom.add(saved)
        let (viewModel, _, lastSession) = makeViewModel(custom: custom)
        lastSession.record(exercise: saved.exercise, requested: .seconds(120))
        custom.delete(id: saved.id)
        #expect(viewModel.exercise == .box)
        #expect(viewModel.custom == nil)
        #expect(viewModel.requested == .seconds(300))
    }

    @Test func startingAfterAnEditRecordsTheSameID() throws {
        let custom = CustomExercisesViewModel(store: CustomExerciseStore(backing: InMemoryDocumentStore()))
        let saved = record("Calm")
        custom.add(saved)
        let (viewModel, _, lastSession) = makeViewModel(custom: custom)
        lastSession.record(exercise: saved.exercise, requested: .seconds(120))
        viewModel.started()
        #expect(lastSession.last.exerciseID == saved.id)
    }

    @Test func showsBoxBreathingAtFiveMinutesWithHapticsOnBeforeAnySession() {
        let (viewModel, _, _) = makeViewModel()
        #expect(viewModel.exercise == .box)
        #expect(viewModel.requested == .seconds(300))
        #expect(viewModel.isHapticsOn)
    }

    @Test func followsTheLastSessionThatStarted() {
        let (viewModel, _, lastSession) = makeViewModel()
        lastSession.record(exercise: .coherent, requested: .seconds(600))
        #expect(viewModel.exercise == .coherent)
        #expect(viewModel.requested == .seconds(600))
    }

    @Test func followsAHapticsChangeMadeOnTheDetail() {
        let (viewModel, settings, _) = makeViewModel()
        settings.setHaptics(isOn: false)
        #expect(viewModel.isHapticsOn == false)
    }

    @Test func startingRecordsTheChoiceAgain() {
        let (viewModel, _, lastSession) = makeViewModel()
        lastSession.record(exercise: .physiologicalSigh, requested: .seconds(60))
        viewModel.started()
        #expect(lastSession.quickStart == QuickStart(exercise: .physiologicalSigh, requested: .seconds(60)))
    }

    @Test func theSummaryReadsMinutesOrClockAndTheHapticsState() {
        #expect(ExerciseText.quickStartSummary(requested: .seconds(300), isHapticsOn: true) == "5 min · Haptics on")
        #expect(ExerciseText.quickStartSummary(requested: .seconds(75), isHapticsOn: false) == "1:15 · Haptics off")
    }

    @Test func theSpokenCardNamesTheExerciseLengthAndHaptics() {
        let spoken = ExerciseText.spokenQuickStart(exercise: .box, requested: .seconds(300), isHapticsOn: false,
                                                   locale: Locale(identifier: "en_US"))
        #expect(spoken == "Box breathing, 5 minutes, Haptics off")
    }

    @Test func soundNamesComeFromTheCatalog() {
        #expect(SoundID.allCases.map { ExerciseText.soundName($0) }
            == ["Soft bell", "Singing bowl", "Chime", "Wood block", "Pulse"])
    }
}
