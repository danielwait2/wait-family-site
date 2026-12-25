import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI

extension KitchenTimers {
    static let shared = KitchenTimers(alarms: SystemTimerAlarms())
}

/// Rings timers with AlarmKit, which sounds through silent mode and Focus on a locked phone.
struct SystemTimerAlarms: TimerAlarms {
    // Not tied to the main actor, so Swift 6 lets the manager's async calls run off it.
    private nonisolated var manager: AlarmManager { .shared }

    func authorize() async -> Bool {
        (try? await manager.requestAuthorization()) == .authorized
    }

    func schedule(_ timer: CookTimer) async throws {
        let title: LocalizedStringResource = "\(timer.recipeTitle): \(timer.label) is up"
        let repeatButton = AlarmButton(text: "Repeat", textColor: .white, systemImageName: "repeat")
        let alert = if #available(iOS 26.1, *) {
            AlarmPresentation.Alert(title: title, secondaryButton: repeatButton, secondaryButtonBehavior: .countdown)
        } else {
            AlarmPresentation.Alert(
                title: title,
                stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"),
                secondaryButton: repeatButton,
                secondaryButtonBehavior: .countdown
            )
        }
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert, countdown: AlarmPresentation.Countdown(title: "\(timer.recipeTitle)")),
            metadata: TimerMetadata(recipeTitle: timer.recipeTitle, label: timer.label),
            tintColor: .accent
        )
        let duration = TimeInterval(timer.seconds)
        _ = try await manager.schedule(id: timer.id, configuration: AlarmManager.AlarmConfiguration(
            countdownDuration: Alarm.CountdownDuration(preAlert: duration, postAlert: duration),
            attributes: attributes,
            secondaryIntent: RepeatTimerIntent(timerID: timer.id)
        ))
    }

    func dismiss(_ id: UUID) {
        let isRinging = (try? manager.alarms)?.first { $0.id == id }?.state == .alerting
        if isRinging { try? manager.stop(id: id) } else { try? manager.cancel(id: id) }
    }

    func activeIDs() -> Set<UUID>? {
        (try? manager.alarms).map { Set($0.map(\.id)) }
    }

    func changes() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let task = Task {
                for await _ in AlarmManager.shared.alarmUpdates { continuation.yield() }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// The system restarts the countdown when Repeat is tapped. This keeps the app's own copy of the timer in step.
struct RepeatTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Repeat timer"
    static let isDiscoverable = false

    @Parameter(title: "Timer")
    var timerID: String

    init() {}

    init(timerID: UUID) {
        self.timerID = timerID.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: timerID) { KitchenTimers.shared.restart(id) }
        return .result()
    }
}
