import ActivityKit
import BreathnestKit
import SwiftUI
import WidgetKit

/// The Live Activity of a Session on the Lock Screen and in the Dynamic Island (ADR 0004). The countdown and the
/// bar are drawn by the system from dates (`timerInterval`), so they run while the app is suspended. Colors are
/// the app's tokens (the same asset catalog), text follows Dynamic Type, VoiceOver reads one combined element.
struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes, state: context.state, isStale: context.isStale)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .activityBackgroundTint(Color(.bg))
                .activitySystemActionForegroundColor(Color(.fg))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PhaseRing(attributes: context.attributes, state: context.state, isStale: context.isStale)
                        .frame(width: 56, height: 56)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 0) {
                        PhaseText(state: context.state, isStale: context.isStale).font(.headline)
                        TimeLeft(state: context.state, isStale: context.isStale).font(.title3.weight(.semibold))
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        Bar(state: context.state, isStale: context.isStale)
                        Buttons(state: context.state, isStale: context.isStale)
                    }
                }
            } compactLeading: {
                PhaseRing(attributes: context.attributes, state: context.state, isStale: context.isStale)
                    .frame(width: 22, height: 22)
            } compactTrailing: {
                TimeLeft(state: context.state, isStale: context.isStale).frame(width: 52)
            } minimal: {
                PhaseRing(attributes: context.attributes, state: context.state, isStale: context.isStale)
                    .frame(width: 22, height: 22)
            }
            .keylineTint(Color(.ring))
        }
    }
}

private struct LockScreenView: View {
    let attributes: SessionActivityAttributes
    let state: SessionActivityState
    let isStale: Bool

    /// The Lock Screen gives an activity about 160 points of height, so everything here is compact.
    var body: some View {
        VStack(spacing: 10) {
            // Phase, time left and Exercise in one row. VoiceOver reads them as one line; the buttons stay apart.
            HStack(alignment: .center, spacing: 12) {
                PhaseText(state: state, isStale: isStale).font(.title3.weight(.semibold))
                TimeLeft(state: state, isStale: isStale)
                    .font(.title2.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .center)
                Text(verbatim: attributes.exerciseName)
                    .font(.footnote).foregroundStyle(Color(.fg2)).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            Bar(state: state, isStale: isStale)
            Buttons(state: state, isStale: isStale)
        }
        .foregroundStyle(Color(.fg))
    }
}

/// The ring of the Session screen: one arc per Phase of the Pattern, lit up to the Phase the Session is in. The
/// system cannot move it between two updates, so it steps at each Phase change (ADR 0004). Without a Phase
/// (the Lead-in, or the app is suspended) it is drawn unlit.
private struct PhaseRing: View {
    let attributes: SessionActivityAttributes
    let state: SessionActivityState
    let isStale: Bool

    var body: some View {
        if let ring = attributes.ring {
            ProgressRingView(
                ring: ring,
                fills: isStale
                    ? ring.fills(phaseIndex: ring.arcs.count, fractionOfPhase: 1)
                    : ring.fills(phaseIndex: state.phaseIndex, fractionOfPhase: state.fractionOfPhase)
            )
        }
    }
}

/// Pause or Resume, and Finish. Both run in the app (`LiveActivityIntent`). Nothing to press once the time is up.
private struct Buttons: View {
    let state: SessionActivityState
    let isStale: Bool

    var body: some View {
        if !isStale {
            HStack(spacing: 8) {
                Button(intent: PauseResumeSessionIntent()) {
                    Text(state.isPaused ? "session.resume" : "session.pause")
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 28)
                }
                .tint(Color(.ring))
                Button(intent: FinishSessionIntent()) {
                    Text("activity.finish")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .tint(Color(.fg2))
            }
        }
    }
}

/// The Phase, or what the Session is doing when the Phase is not known: Lead-in, paused, running, done.
private struct PhaseText: View {
    let state: SessionActivityState
    let isStale: Bool

    var body: some View {
        Text(key)
    }

    private var key: LocalizedStringKey {
        if isStale { return "activity.done" }
        if state.isPaused { return "activity.paused" }
        if state.isLeadIn { return "session.leadIn.title" }
        switch state.phase {
        case .inhale: return "phase.inhale"
        case .hold: return "phase.hold"
        case .exhale: return "phase.exhale"
        case .rest: return "phase.rest"
        case nil: return "activity.running"
        }
    }
}

/// The time left, in full as `4:32`: counted down by the system while running, fixed while paused or in the
/// Lead-in. The range runs from the start of the Session to its end, never from "now", so the system always has
/// a whole interval to draw and shows no placeholder dashes.
private struct TimeLeft: View {
    let state: SessionActivityState
    let isStale: Bool

    var body: some View {
        Group {
            if isStale {
                Text(verbatim: format(0))
            } else if state.isPaused || state.isLeadIn {
                Text(verbatim: format(state.timeLeft))
            } else {
                Text(timerInterval: state.startsAt ... state.endsAt, countsDown: true, showsHours: false)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .multilineTextAlignment(.leading)
    }

    private func format(_ seconds: TimeInterval) -> String {
        let whole = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}

/// The progress of the whole Session as a bar: filled by the system from the dates while running.
private struct Bar: View {
    let state: SessionActivityState
    let isStale: Bool

    var body: some View {
        Group {
            if isStale {
                ProgressView(value: 1)
            } else if state.isPaused || state.isLeadIn {
                ProgressView(value: state.total > 0 ? 1 - state.timeLeft / state.total : 0)
            } else {
                ProgressView(timerInterval: state.startsAt ... state.endsAt, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
            }
        }
        .tint(Color(.ring))
        .accessibilityHidden(true)
    }
}
