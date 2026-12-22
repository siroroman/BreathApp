import ActivityKit
import BreathnestKit
import UIKit

/// The Live Activity of a Session through ActivityKit (ADR 0004). Where Live Activities are off or the request
/// fails, the Session runs without one.
///
/// While the app only plays audio in the background, iOS forbids it to update the activity, so the end of a Session
/// with the screen locked cannot be sent. The activity is therefore stale at the end of the Session, and a stale one
/// shows Done and Start again. iOS makes it stale no sooner than 2 minutes after the last update it accepted. The
/// activities left by an earlier run are ended at launch by `endLeftovers()`.
@MainActor
final class LiveActivityController: SessionActivity {
    private var activity: Activity<SessionActivityAttributes>?

    func start(exerciseName: String, state: SessionActivityState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        activity = try? Activity.request(
            attributes: SessionActivityAttributes(exerciseName: exerciseName),
            content: Self.content(state),
            pushType: nil
        )
    }

    func update(_ state: SessionActivityState) {
        guard let activity else { return }
        let content = Self.content(state)
        // `Activity` is not marked `Sendable`; it is only touched from these calls.
        nonisolated(unsafe) let unsafe = activity
        Task { await unsafe.update(content) }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        nonisolated(unsafe) let unsafe = activity
        Task { await unsafe.end(nil, dismissalPolicy: .immediate) }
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
