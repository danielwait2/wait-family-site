import Foundation
import Observation

struct CookTimer: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let recipeTitle: String
    let label: String
    let seconds: Int
    var endsAt: Date

    func isDone(at date: Date) -> Bool { endsAt <= date }

    /// Time left, such as "0:42" or "1:05:00".
    func countdown(at date: Date) -> String {
        let total = max(0, Int(endsAt.timeIntervalSince(date).rounded(.up)))
        let seconds = String(format: "%02d", total % 60)
        guard total >= 3600 else { return "\(total / 60):\(seconds)" }
        return "\(total / 3600):\(String(format: "%02d", total % 3600 / 60)):\(seconds)"
    }
}

/// The system alarms that ring when timers end, even on a locked phone.
@MainActor
protocol TimerAlarms {
    func authorize() async -> Bool
    func schedule(_ timer: CookTimer) async throws
    func dismiss(_ id: UUID)
    /// Alarms still counting down or ringing, or nil when the system can't say.
    func activeIDs() -> Set<UUID>?
    func changes() -> AsyncStream<Void>
}

/// The timers shown in the app, kept in step with the alarms that ring for them.
@MainActor
@Observable
final class KitchenTimers {
    enum Problem: Error, Equatable {
        case notAllowed
        case failed
    }

    private(set) var timers: [CookTimer] = []

    private let alarms: TimerAlarms
    private let defaults: UserDefaults
    private let now: () -> Date
    private static let key = "kitchenTimers"

    init(alarms: TimerAlarms, defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.alarms = alarms
        self.defaults = defaults
        self.now = now
        timers = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([CookTimer].self, from: $0) } ?? []
        sync()
    }

    /// Starts a timer only if it will be able to ring.
    func start(_ duration: StepTimers.Duration, for recipeTitle: String) async throws(Problem) {
        guard await alarms.authorize() else { throw .notAllowed }
        let timer = CookTimer(
            id: UUID(), recipeTitle: recipeTitle, label: duration.label, seconds: duration.seconds,
            endsAt: now().addingTimeInterval(TimeInterval(duration.seconds))
        )
        do {
            try await alarms.schedule(timer)
        } catch {
            throw .failed
        }
        timers.append(timer)
        persist()
    }

    /// Cancels a running timer or silences one that is ringing.
    func dismiss(_ timer: CookTimer) {
        alarms.dismiss(timer.id)
        timers.removeAll { $0.id == timer.id }
        persist()
    }

    /// Called when Repeat is tapped on the alert, which starts the same countdown again.
    func restart(_ id: UUID) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        timers[index].endsAt = now().addingTimeInterval(TimeInterval(timers[index].seconds))
        persist()
    }

    /// Follows alarms stopped from the lock screen, for as long as the app runs.
    func followAlarms() async {
        for await _ in alarms.changes() { sync() }
    }

    private func sync() {
        guard let active = alarms.activeIDs() else { return }
        let remaining = timers.filter { active.contains($0.id) }
        guard remaining != timers else { return }
        timers = remaining
        persist()
    }

    private func persist() {
        defaults.set(try? JSONEncoder().encode(timers), forKey: Self.key)
    }
}
