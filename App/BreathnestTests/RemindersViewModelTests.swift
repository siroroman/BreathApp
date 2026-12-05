import BreathnestKit
import BreathnestKitTesting
import Foundation
import Synchronization
import Testing

@testable import Breathnest

private final class StubNotifier: ReminderNotifier {
    private struct State {
        var permission: NotificationPermission
        var grants: Bool
        var requestCount = 0
        var scheduled: [ReminderRequest] = []
        var cancelled: [String] = []
        var pending: Set<String> = []
        var onFirstCancel: (@MainActor @Sendable () async -> Void)?
        var onFirstSchedule: (@MainActor @Sendable () async -> Void)?
    }

    private let state: Mutex<State>

    init(permission: NotificationPermission = .allowed, grants: Bool = true) {
        state = Mutex(State(permission: permission, grants: grants))
    }

    var requestCount: Int { state.withLock { $0.requestCount } }
    var scheduled: [ReminderRequest] { state.withLock { $0.scheduled } }
    var cancelled: [String] { state.withLock { $0.cancelled } }
    /// The newest request scheduled under `identifier`, which is the one the system would keep.
    func scheduledLast(for identifier: String) -> ReminderRequest? {
        state.withLock { $0.scheduled.last { $0.identifier == identifier } }
    }

    /// What the system would still deliver: scheduled and not cancelled since.
    var pending: Set<String> { state.withLock { $0.pending } }

    /// Runs once, inside the first `cancel`, to switch a Reminder while a sync is suspended.
    func onFirstCancel(_ action: @escaping @MainActor @Sendable () async -> Void) {
        state.withLock { $0.onFirstCancel = action }
    }

    /// Runs once at the start of the first `schedule`, before it takes effect, like the adapter suspending per day.
    func onFirstSchedule(_ action: @escaping @MainActor @Sendable () async -> Void) {
        state.withLock { $0.onFirstSchedule = action }
    }

    func set(permission: NotificationPermission) { state.withLock { $0.permission = permission } }

    func permission() async -> NotificationPermission { state.withLock { $0.permission } }
    func requestPermission() async -> Bool {
        state.withLock { state in
            state.requestCount += 1
            if state.permission == .notDetermined { state.permission = state.grants ? .allowed : .denied }
            return state.permission == .allowed
        }
    }

    func schedule(_ requests: [ReminderRequest]) async {
        let action = state.withLock { state in
            defer { state.onFirstSchedule = nil }
            return state.onFirstSchedule
        }
        await action?()
        state.withLock { state in
            state.scheduled += requests
            state.pending.formUnion(requests.map(\.identifier))
        }
    }

    func cancel(identifiers: [String]) async {
        let action = state.withLock { state in
            state.cancelled += identifiers
            state.pending.subtract(identifiers)
            defer { state.onFirstCancel = nil }
            return state.onFirstCancel
        }
        await action?()
    }
}

@MainActor
@Suite struct RemindersViewModelTests {
    private let bytes = InMemoryDocumentStore()

    private func model(_ notifier: StubNotifier) -> RemindersViewModel {
        RemindersViewModel(
            store: bytes, notifier: notifier, knownExerciseIDs: { Set(Exercise.builtIn.map(\.id)) }
        )
    }

    @Test func addingSavesTheReminderAndSchedulesOneRequestPerDay() async {
        let notifier = StubNotifier()
        let model = model(notifier)
        let added = await model.add(hour: 7, minute: 30, weekdays: [2, 3], exerciseID: "box")
        #expect(added)
        #expect(model.reminders.count == 1)
        #expect(notifier.scheduled.map(\.weekday) == [2, 3])
        #expect(notifier.scheduled.allSatisfy { $0.hour == 7 && $0.minute == 30 && $0.exerciseID == "box" })
    }

    @Test func theFirstAddAsksForPermissionAndAGrantSchedules() async {
        let notifier = StubNotifier(permission: .notDetermined, grants: true)
        let model = model(notifier)
        let added = await model.add(hour: 8, minute: 0, weekdays: [1], exerciseID: "box")
        #expect(added)
        #expect(notifier.requestCount == 1)
        #expect(model.permission == .allowed)
    }

    @Test func aDeniedPermissionSavesAndSchedulesNothingAndIsShown() async {
        let notifier = StubNotifier(permission: .notDetermined, grants: false)
        let model = model(notifier)
        let added = await model.add(hour: 8, minute: 0, weekdays: [1], exerciseID: "box")
        #expect(!added)
        #expect(model.permission == .denied)
        #expect(model.reminders.isEmpty)
        #expect(notifier.scheduled.isEmpty)
    }

    @Test func anAlreadyDeniedPermissionIsNotAskedAgain() async {
        let notifier = StubNotifier(permission: .denied)
        let model = model(notifier)
        _ = await model.add(hour: 8, minute: 0, weekdays: [1], exerciseID: "box")
        #expect(notifier.requestCount == 0)
        #expect(model.permission == .denied)
    }

    @Test func anInvalidReminderIsNotAdded() async {
        let notifier = StubNotifier()
        let model = model(notifier)
        let added = await model.add(hour: 8, minute: 0, weekdays: [], exerciseID: "box")
        #expect(!added)
        #expect(model.reminders.isEmpty)
    }

    @Test func theSwitchCancelsAndSchedulesAgain() async throws {
        let notifier = StubNotifier()
        let model = model(notifier)
        _ = await model.add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        let id = try #require(model.reminders.first?.id)
        let before = notifier.scheduled.count
        await model.setEnabled(false, for: id)
        #expect(model.reminders.first?.isEnabled == false)
        #expect(notifier.scheduled.count == before)
        #expect(notifier.cancelled.contains("\(id).2"))
        await model.setEnabled(true, for: id)
        #expect(model.reminders.first?.isEnabled == true)
        #expect(notifier.scheduled.count == before + 1)
    }

    @Test func turningOnWhileDeniedChangesNothingAndShowsTheDeniedState() async throws {
        let notifier = StubNotifier()
        let model = model(notifier)
        _ = await model.add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        let id = try #require(model.reminders.first?.id)
        await model.setEnabled(false, for: id)
        notifier.set(permission: .denied)
        await model.setEnabled(true, for: id)
        #expect(model.reminders.first?.isEnabled == false)
        #expect(model.permission == .denied)
    }

    @Test func deletingRemovesTheReminderAndCancelsItsNotifications() async throws {
        let notifier = StubNotifier()
        let model = model(notifier)
        _ = await model.add(hour: 7, minute: 30, weekdays: [2, 3], exerciseID: "box")
        _ = await model.add(hour: 9, minute: 0, weekdays: [4], exerciseID: "box")
        let doomed = try #require(model.reminders.first?.id)
        let kept = try #require(model.reminders.last?.id)
        await model.delete(doomed)
        #expect(model.reminders.map(\.id) == [kept])
        #expect(notifier.pending == ["\(kept).4"])
        #expect((1 ... 7).allSatisfy { notifier.cancelled.contains("\(doomed).\($0)") })
    }

    @Test func aDeletedReminderStaysGoneAfterARelaunch() async throws {
        let first = StubNotifier()
        let model = model(first)
        _ = await model.add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        try await model.delete(#require(model.reminders.first?.id))
        let second = StubNotifier()
        let relaunched = self.model(second)
        await relaunched.start()
        #expect(relaunched.reminders.isEmpty)
        #expect(second.scheduled.isEmpty)
    }

    @Test func deletingWhileDeniedStillRemovesIt() async throws {
        let notifier = StubNotifier()
        let model = model(notifier)
        _ = await model.add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        notifier.set(permission: .denied)
        try await model.delete(#require(model.reminders.first?.id))
        #expect(model.reminders.isEmpty)
    }

    @Test func deletingAnUnknownReminderChangesNothing() async {
        let notifier = StubNotifier()
        let model = model(notifier)
        _ = await model.add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        await model.delete("no-such-reminder")
        #expect(model.reminders.count == 1)
    }

    @Test func remindersSurviveARelaunchAndAreScheduledAgain() async {
        let first = StubNotifier()
        _ = await model(first).add(hour: 7, minute: 30, weekdays: [2, 4], exerciseID: "box")
        let second = StubNotifier()
        let relaunched = model(second)
        #expect(relaunched.reminders.count == 1)
        await relaunched.start()
        #expect(second.scheduled.map(\.weekday) == [2, 4])
    }

    @Test func startReadsThePermissionSoACoveredBannerCanClear() async {
        let notifier = StubNotifier(permission: .denied)
        let model = model(notifier)
        await model.start()
        #expect(model.permission == .denied)
        notifier.set(permission: .allowed)
        await model.start()
        #expect(model.permission == .allowed)
    }

    @Test func startsThatOverlapShareOneSync() async {
        let seed = StubNotifier()
        _ = await model(seed).add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        let notifier = StubNotifier()
        let relaunched = model(notifier)
        async let first: Void = relaunched.start()
        async let second: Void = relaunched.start()
        _ = await (first, second)
        #expect(notifier.scheduled.count == 1)
        await relaunched.start()
        #expect(notifier.scheduled.count == 2)
    }

    @Test func turningOnBeforeTheFirstAskAsksAndAGrantTurnsItOn() async throws {
        let notifier = StubNotifier()
        let model = model(notifier)
        _ = await model.add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        let id = try #require(model.reminders.first?.id)
        await model.setEnabled(false, for: id)
        notifier.set(permission: .notDetermined)
        await model.setEnabled(true, for: id)
        #expect(notifier.requestCount == 1)
        #expect(model.reminders.first?.isEnabled == true)
        #expect(model.permission == .allowed)
    }

    @Test func turningOnBeforeTheFirstAskAndRefusingKeepsItOffAndShowsDenied() async throws {
        let notifier = StubNotifier(grants: false)
        let model = model(notifier)
        _ = await model.add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        let id = try #require(model.reminders.first?.id)
        await model.setEnabled(false, for: id)
        notifier.set(permission: .notDetermined)
        await model.setEnabled(true, for: id)
        #expect(model.reminders.first?.isEnabled == false)
        #expect(model.permission == .denied)
    }

    @Test func aSwitchTurnedOffDuringASyncStaysCancelled() async throws {
        let first = StubNotifier()
        _ = await model(first).add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        let notifier = StubNotifier()
        let relaunched = model(notifier)
        let id = try #require(relaunched.reminders.first?.id)
        notifier.onFirstCancel { await relaunched.setEnabled(false, for: id) }
        await relaunched.start()
        #expect(relaunched.reminders.first?.isEnabled == false)
        #expect(notifier.scheduled.isEmpty)
    }

    @Test func aSwitchTurnedOffWhileTheRemindersAreBeingScheduledLeavesNothingPending() async throws {
        let first = StubNotifier()
        _ = await model(first).add(hour: 7, minute: 30, weekdays: [2, 4], exerciseID: "box")
        let notifier = StubNotifier()
        let relaunched = model(notifier)
        let id = try #require(relaunched.reminders.first?.id)
        notifier.onFirstSchedule { await relaunched.setEnabled(false, for: id) }
        await relaunched.start()
        #expect(relaunched.reminders.first?.isEnabled == false)
        #expect(notifier.pending.isEmpty)
    }

    @Test func updatingChangesTheReminderKeepsItsIdAndSchedulesTheNewTime() async throws {
        let notifier = StubNotifier()
        let model = model(notifier)
        _ = await model.add(hour: 7, minute: 30, weekdays: [2, 3], exerciseID: "box")
        let id = try #require(model.reminders.first?.id)
        let updated = await model.update(id: id, hour: 9, minute: 15, weekdays: [4], exerciseID: "coherent")
        #expect(updated)
        #expect(model.reminders.map(\.id) == [id])
        #expect(model.reminders.first?.hour == 9 && model.reminders.first?.weekdays == [4])
        #expect(model.reminders.first?.exerciseID == "coherent")
        #expect(notifier.pending == ["\(id).4"])
    }

    @Test func updatingKeepsAReminderThatIsOffOff() async throws {
        let notifier = StubNotifier()
        let model = model(notifier)
        _ = await model.add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        let id = try #require(model.reminders.first?.id)
        await model.setEnabled(false, for: id)
        _ = await model.update(id: id, hour: 9, minute: 0, weekdays: [3], exerciseID: "box")
        #expect(model.reminders.first?.isEnabled == false)
        #expect(notifier.pending.isEmpty)
    }

    @Test func anInvalidOrUnknownUpdateChangesNothing() async throws {
        let notifier = StubNotifier()
        let model = model(notifier)
        _ = await model.add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        let id = try #require(model.reminders.first?.id)
        let noDay = await model.update(id: id, hour: 9, minute: 0, weekdays: [], exerciseID: "box")
        let unknown = await model.update(id: "nope", hour: 9, minute: 0, weekdays: [3], exerciseID: "box")
        #expect(!noDay && !unknown)
        #expect(model.reminders.first?.hour == 7)
    }

    @Test func anUpdateSurvivesARelaunch() async throws {
        let notifier = StubNotifier()
        let first = model(notifier)
        _ = await first.add(hour: 7, minute: 30, weekdays: [2], exerciseID: "box")
        let id = try #require(first.reminders.first?.id)
        _ = await first.update(id: id, hour: 20, minute: 0, weekdays: [5], exerciseID: "box")
        #expect(model(StubNotifier()).reminders.first?.hour == 20)
    }

    @Test func anEditDuringASyncLeavesOnlyTheNewRequestsPending() async throws {
        let first = StubNotifier()
        _ = await model(first).add(hour: 7, minute: 30, weekdays: [2, 3], exerciseID: "box")
        let notifier = StubNotifier()
        let relaunched = model(notifier)
        let id = try #require(relaunched.reminders.first?.id)
        notifier
            .onFirstSchedule { await relaunched.update(id: id, hour: 9, minute: 15, weekdays: [4], exerciseID: "box") }
        await relaunched.start()
        #expect(notifier.pending == ["\(id).4"])
        #expect(notifier.scheduledLast(for: "\(id).4")?.hour == 9)
    }

    @Test func aDeleteDuringASyncLeavesNothingPending() async throws {
        let first = StubNotifier()
        _ = await model(first).add(hour: 7, minute: 30, weekdays: [2, 4], exerciseID: "box")
        let notifier = StubNotifier()
        let relaunched = model(notifier)
        let id = try #require(relaunched.reminders.first?.id)
        notifier.onFirstSchedule { await relaunched.delete(id) }
        await relaunched.start()
        #expect(relaunched.reminders.isEmpty)
        #expect(notifier.pending.isEmpty)
    }
}
