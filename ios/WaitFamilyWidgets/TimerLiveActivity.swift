import AlarmKit
import SwiftUI
import WidgetKit

@main
struct WaitFamilyWidgets: WidgetBundle {
    var body: some Widget { TimerLiveActivity() }
}

/// A running timer on the lock screen and in the Dynamic Island. The system draws the alert when it ends.
struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<TimerMetadata>.self) { context in
            HStack(spacing: 14) {
                Image(systemName: "timer")
                    .font(.title2)
                    .foregroundStyle(Self.glow)
                TimerNames(metadata: context.attributes.metadata)
                Spacer(minLength: 12)
                Countdown(state: context.state)
                    .font(.system(size: 34, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(18)
            .activityBackgroundTint(Self.ink)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    TimerNames(metadata: context.attributes.metadata).padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Countdown(state: context.state)
                        .font(.title.weight(.semibold))
                        .padding(.trailing, 6)
                }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(Self.glow)
            } compactTrailing: {
                Countdown(state: context.state).frame(maxWidth: 56)
            } minimal: {
                Image(systemName: "timer").foregroundStyle(Self.glow)
            }
        }
    }

    // --ink from client/src/index.css, and its accent lightened to read on a dark background.
    private static let ink = Color(red: 0x2B / 255, green: 0x21 / 255, blue: 0x1B / 255)
    private static let glow = Color(red: 0xF2 / 255, green: 0xA0 / 255, blue: 0x7B / 255)
}

private struct TimerNames: View {
    let metadata: TimerMetadata?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(metadata?.recipeTitle ?? "Wait Family")
                .font(.system(.headline, design: .serif))
                .lineLimit(2)
            Text("\(metadata?.label ?? "Kitchen") timer")
                .font(.subheadline)
                .opacity(0.8)
        }
    }
}

private struct Countdown: View {
    let state: AlarmPresentationState

    var body: some View {
        switch state.mode {
        case .countdown(let countdown):
            Text(timerInterval: countdown.startDate...max(countdown.startDate, countdown.fireDate), countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        case .paused:
            Text("Paused")
        case .alert:
            Text("Time’s up")
        @unknown default:
            EmptyView()
        }
    }
}
