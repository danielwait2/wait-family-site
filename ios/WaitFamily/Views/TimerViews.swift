import SwiftUI
import UIKit

/// A button for each time written in a step.
struct StepTimerButtons: View {
    let step: String
    let recipeTitle: String

    @Environment(KitchenTimers.self) private var timers
    @Environment(\.openURL) private var openURL
    @State private var isStarting = false
    @State private var isNotAllowed = false
    @State private var didFail = false

    var body: some View {
        let durations = StepTimers.durations(in: step)
        if !durations.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons(durations) }
                VStack(alignment: .leading, spacing: 8) { buttons(durations) }
            }
            .disabled(isStarting)
            .alert("Timers need your permission", isPresented: $isNotAllowed) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                Button("Not now", role: .cancel) {}
            } message: {
                Text("Turn on Alarms for Wait Family in Settings so timers can ring when your iPhone is locked.")
            }
            .alert("Couldn’t start the timer", isPresented: $didFail) {
                Button("OK") {}
            } message: {
                Text("Please try again.")
            }
        }
    }

    private func buttons(_ durations: [StepTimers.Duration]) -> some View {
        ForEach(durations, id: \.self) { duration in
            Button("Start \(duration.label) timer", systemImage: "timer") { start(duration) }
                .buttonStyle(ChipStyle(kind: .accent))
        }
    }

    private func start(_ duration: StepTimers.Duration) {
        isStarting = true
        Task {
            defer { isStarting = false }
            do throws(KitchenTimers.Problem) {
                try await timers.start(duration, for: recipeTitle)
            } catch {
                switch error {
                case .notAllowed: isNotAllowed = true
                case .failed: didFail = true
                }
            }
        }
    }
}

/// Every running timer, soonest first.
struct TimerTray: View {
    @Environment(KitchenTimers.self) private var timers

    var body: some View {
        if !timers.timers.isEmpty {
            VStack(spacing: 8) {
                ForEach(timers.timers.sorted { $0.endsAt < $1.endsAt }) { TimerRow(timer: $0) }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 8)
            // The tray is always on screen, so it stops growing before it crowds out the recipe.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }
}

private struct TimerRow: View {
    let timer: CookTimer

    @Environment(KitchenTimers.self) private var timers

    var body: some View {
        // Counting from the timer's own start keeps the ticks in step with its end.
        TimelineView(.periodic(from: timer.endsAt.addingTimeInterval(-Double(timer.seconds)), by: 1)) { context in
            let isDone = timer.isDone(at: context.date)
            HStack(spacing: 14) {
                Image(systemName: "timer").font(.title3).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(isDone ? "Time’s up" : timer.countdown(at: context.date))
                        .textStyle(.bodyBold)
                        .monospacedDigit()
                        .accessibilityIdentifier("timer-countdown")
                    Text("\(timer.label) · \(timer.recipeTitle)").textStyle(.caption).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button(isDone ? "Stop timer" : "Cancel timer", systemImage: "xmark") { timers.dismiss(timer) }
                    .labelStyle(.iconOnly)
                    .frame(width: Metrics.tapTarget, height: Metrics.tapTarget)
                    .contentShape(.rect)
            }
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .padding(.vertical, 8)
            .foregroundStyle(.white)
            .background(isDone ? Color.accent : .ink, in: .rect(cornerRadius: Metrics.radius))
        }
    }
}

extension View {
    /// Keeps running timers in sight at the bottom of a screen.
    func timerTray() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { TimerTray() }
    }
}
