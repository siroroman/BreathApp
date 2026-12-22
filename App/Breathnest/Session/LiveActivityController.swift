import ActivityKit
import BreathnestKit
import UIKit

/// The Live Activity of a Session through ActivityKit (ADR 0004). Where Live Activities are off or the request
/// fails, the Session runs without one. The activity is stale at the end of the Session, so one that nobody
/// updated reads "Done"; the ones left by an earlier run are ended at launch by `endLeftovers()`.
@MainActor
final class LiveActivityController: SessionActivity {
    /// Longer than the closing phrase of the voice.
    private static let quietDelay: Duration = .seconds(4)

    private var activity: Activity<SessionActivityAttributes>?
    private var latest: SessionActivityState?

    func start(exerciseName: String, pattern: Pattern, state: SessionActivityState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        activity = try? Activity.request(
            attributes: SessionActivityAttributes(
                exerciseName: exerciseName, phaseKinds: pattern.phases.map(\.kind),
                phaseSeconds: pattern.phases.map {
                    Double($0.duration.components.seconds) + Double($0.duration.components.attoseconds) / 1e18
                }
            ),
            content: Self.content(state),
            pushType: nil
        )
    }

    func update(_ state: SessionActivityState) {
        guard let activity else { return }
        latest = state
        let content = Self.content(state)
        // `Activity` is not marked `Sendable`; it is only touched from these calls.
        nonisolated(unsafe) let unsafe = activity
        guard state.isCompleted, UIApplication.shared.applicationState != .active else {
            Task { await unsafe.update(content) }
            return
        }
        // iOS drops updates from an app that plays audio in the background, so the end is sent once it is quiet.
        // The background task keeps the app running meanwhile.
        let background = UIApplication.shared.beginBackgroundTask()
        Task {
            try? await Task.sleep(for: Self.quietDelay)
            // Not when Start again or Done came first.
            if self.activity?.id == unsafe.id, self.latest?.isCompleted == true { await unsafe.update(content) }
            UIApplication.shared.endBackgroundTask(background)
        }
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
