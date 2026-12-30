import ActivityKit
import BreathnestKit

/// The Live Activity of a Session (ADR 0004). This file is in the app and in the `BreathnestLiveActivity`
/// extension: both must see the same type. The dynamic state is the Kit's `SessionActivityState`.
struct SessionActivityAttributes: ActivityAttributes {
    typealias ContentState = SessionActivityState

    /// The text of the Exercise, looked up by the app when the Session starts.
    let exerciseName: String
}
