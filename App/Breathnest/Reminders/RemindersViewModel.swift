import BreathnestKit
import Observation

/// The Reminders the user saved, the notification permission and the scheduling that follows them (ADR 0002,
/// ADR 0003). Loads once, writes through `SavedDocument` on each change and keeps the system's notifications in
/// step with the saved list. It holds no text: the view words the states.
@MainActor
@Observable
final class RemindersViewModel {
    private(set) var reminders: [Reminder]
    /// What the system says about notifications. The denied state is explained on the Reminder screen.
    private(set) var permission: NotificationPermission = .notDetermined
    @ObservationIgnored private let document: SavedDocument<RemindersDocument>
    @ObservationIgnored private let notifier: any ReminderNotifier
    @ObservationIgnored private let scheduler: ReminderScheduler
    @ObservationIgnored private let knownExerciseIDs: @MainActor () -> Set<String>
    @ObservationIgnored private var sync: Task<Void, Never>?

    init(
        store: any DocumentStore, notifier: any ReminderNotifier,
        knownExerciseIDs: @escaping @MainActor () -> Set<String>
    ) {
        document = SavedDocument(store: store)
        self.notifier = notifier
        scheduler = ReminderScheduler(notifier: notifier)
        self.knownExerciseIDs = knownExerciseIDs
        reminders = document.value.items
    }

    /// For a launch and for coming back to the app: reads the permission and schedules every Reminder again, so the
    /// system matches the saved list (after a relaunch, a custom Exercise that is gone, or a change in iOS Settings).
    /// A call that arrives while one is running joins it instead of cancelling and scheduling a second time.
    func start() async {
        if let sync { return await sync.value }
        let task = Task { await runSync() }
        sync = task
        await task.value
        sync = nil
    }

    private func runSync() async {
        permission = await notifier.permission()
        // One Reminder at a time, read again after the cancel: a switch turned off while the cancel was suspended
        // must not be scheduled from the old snapshot.
        for id in reminders.map(\.id) {
            guard let stale = reminders.first(where: { $0.id == id }) else { continue }
            await scheduler.cancel(stale)
            guard let current = reminders.first(where: { $0.id == id }) else { continue }
            await scheduler.schedule(current, knownExerciseIDs: knownExerciseIDs())
            // The adapter suspends per day, so the Reminder may have changed meanwhile. A change already cancelled and
            // scheduled its own values, so cancel what this sync added and put the saved values back (nothing for a
            // Reminder that is gone or off).
            if let latest = reminders.first(where: { $0.id == id }), latest == current { continue }
            await scheduler.cancel(current)
            if let latest = reminders.first(where: { $0.id == id }) {
                await scheduler.schedule(latest, knownExerciseIDs: knownExerciseIDs())
            }
        }
    }

    /// Asks for permission the first time. Returns `false`, with nothing saved or scheduled, when the permission is
    /// denied or the values are not a Reminder.
    @discardableResult
    func add(hour: Int, minute: Int, weekdays: Set<Int>, exerciseID: String) async -> Bool {
        guard let reminder = Reminder(
            hour: hour, minute: minute, weekdays: weekdays, exerciseID: exerciseID, isEnabled: true
        ) else { return false }
        guard await isAllowed(asking: true) else { return false }
        reminders.append(reminder)
        document.update(RemindersDocument(items: reminders))
        await scheduler.apply(reminder, knownExerciseIDs: knownExerciseIDs())
        return true
    }

    /// Turning one on needs the permission and asks for it the first time; with it denied the switch stays off and the
    /// denied state shows.
    func setEnabled(_ isEnabled: Bool, for id: Reminder.ID) async {
        guard let index = reminders.firstIndex(where: { $0.id == id }) else { return }
        if isEnabled, await !isAllowed(asking: true) { return }
        reminders[index].isEnabled = isEnabled
        document.update(RemindersDocument(items: reminders))
        await scheduler.apply(reminders[index], knownExerciseIDs: knownExerciseIDs())
    }

    /// Saves new values for a Reminder: the same id and the same switch, so it stays on or off. It needs no
    /// permission, because it turns nothing on. Returns `false`, with nothing changed, for an unknown Reminder or
    /// values that are not a Reminder.
    @discardableResult
    func update(id: Reminder.ID, hour: Int, minute: Int, weekdays: Set<Int>, exerciseID: String) async -> Bool {
        guard let index = reminders.firstIndex(where: { $0.id == id }),
              let changed = Reminder(
                  id: id, hour: hour, minute: minute, weekdays: weekdays, exerciseID: exerciseID,
                  isEnabled: reminders[index].isEnabled
              )
        else { return false }
        let old = reminders[index]
        reminders[index] = changed
        document.update(RemindersDocument(items: reminders))
        // The days may have changed, so cancel from the old values (the identifiers hold the id and the day).
        await scheduler.cancel(old)
        await scheduler.apply(changed, knownExerciseIDs: knownExerciseIDs())
        return true
    }

    /// Removes a Reminder and cancels its pending and delivered notifications. It needs no permission: with it denied
    /// the Reminder can still go. The list is saved before the cancel, so a sync that is running finds it gone.
    func delete(_ id: Reminder.ID) async {
        guard let index = reminders.firstIndex(where: { $0.id == id }) else { return }
        let removed = reminders.remove(at: index)
        document.update(RemindersDocument(items: reminders))
        await scheduler.cancel(removed)
    }

    private func isAllowed(asking: Bool) async -> Bool {
        permission = await notifier.permission()
        if permission == .notDetermined, asking {
            _ = await notifier.requestPermission()
            permission = await notifier.permission()
        }
        return permission == .allowed
    }
}
