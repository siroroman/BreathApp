import ActivityKit
import BreathnestKit
import UIKit

/// The Live Activity of a Session through ActivityKit (ADR 0004). Where Live Activities are off or the request
/// fails, the Session runs without one.
///
/// While the app only plays audio in the background, iOS forbids it to update the activity, but not to end it. So a
/// Session that completes off screen ends its activity with the completed state: the card stays on the Lock Screen
/// with Done and Start again, and Start again asks for a new one. Where nothing runs at the end (Sound and Voice off),
/// the stale date turns the card instead, no sooner than 2 minutes after the last update iOS accepted. The activities
/// left by an earlier run are dismissed at launch by `endLeftovers()`.
@MainActor
final class LiveActivityController: SessionActivity {
    private var activity: Activity<SessionActivityAttributes>?
    /// Ended with the completed state: still on the Lock Screen, but it takes no more updates.
    private var isEnded = false

    func start(exerciseName: String, state: SessionActivityState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        request(SessionActivityAttributes(exerciseName: exerciseName), state: state)
    }

    func update(_ state: SessionActivityState) {
        guard let activity else { return }
        // Start again after the end. Off screen iOS takes a new activity only from the press of a button, so this
        // asks for it before returning.
        if isEnded {
            end()
            request(activity.attributes, state: state)
            return
        }
        let content = Self.content(state)
        // `Activity` is not marked `Sendable`; it is only touched from these calls.
        nonisolated(unsafe) let unsafe = activity
        guard state.isCompleted, UIApplication.shared.applicationState != .active else {
            Task { await unsafe.update(content) }
            return
        }
        isEnded = true
        // With the voice off the audio is released at once, so a background task keeps the app running meanwhile.
        let background = UIApplication.shared.beginBackgroundTask()
        Task {
            await unsafe.end(content, dismissalPolicy: .default)
            UIApplication.shared.endBackgroundTask(background)
        }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        nonisolated(unsafe) let unsafe = activity
        Task { await unsafe.end(nil, dismissalPolicy: .immediate) }
    }

    private func request(_ attributes: SessionActivityAttributes, state: SessionActivityState) {
        activity = try? Activity.request(attributes: attributes, content: Self.content(state), pushType: nil)
        isEnded = false
    }

    /// ActivityKit does not end an activity when the app is killed. At launch nothing is running, so every
    /// activity of the app is a leftover.
    static func endLeftovers() {
        for activity in Activity<SessionActivityAttributes>.activities {
            nonisolated(unsafe) let unsafe = activity
            Task { await unsafe.end(nil, dismissalPolicy: .immediate) }
        }
    }

    private static func content(_ state: SessionActivityState) -> ActivityContent<SessionActivityState> {
        // While paused or completed nothing counts down, so the activity does not go stale.
        ActivityContent(state: state, staleDate: state.isPaused || state.isCompleted ? nil : state.endsAt)
    }
}
