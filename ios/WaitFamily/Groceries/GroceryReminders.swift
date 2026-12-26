@preconcurrency import EventKit
import Foundation
import Observation

/// Puts groceries in a list in Apple Reminders. Reminders keeps the list, so the app has no copy of its own.
/// EventKit can't make a list that sorts by aisle or tell which lists do, so the reader makes and picks one.
@MainActor
@Observable
final class GroceryReminders {
    enum Problem: Error {
        case notAllowed
        case listIsGone
        case failed
    }

    struct List: Identifiable, Hashable {
        let id: String
        let title: String
    }

    private(set) var lists: [List] = []
    private(set) var chosenID: String?

    private let events = EKEventStore()
    private let defaults: UserDefaults
    private static let key = "groceryListID"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        chosenID = defaults.string(forKey: Self.key)
        refresh()
    }

    var isAllowed: Bool { EKEventStore.authorizationStatus(for: .reminder) == .fullAccess }

    /// The list groceries go to, or nil until one is chosen or after it was deleted.
    var chosen: List? { lists.first { $0.id == chosenID } }

    func choose(_ list: List) {
        chosenID = list.id
        defaults.set(list.id, forKey: Self.key)
    }

    /// Asks for permission the first time.
    func authorize() async throws(Problem) {
        let isGranted = await withCheckedContinuation { continuation in
            events.requestFullAccessToReminders { @Sendable granted, _ in continuation.resume(returning: granted) }
        }
        guard isGranted else { throw .notAllowed }
        refresh()
    }

    /// Picks up lists added or renamed in Reminders.
    func refresh() {
        guard isAllowed else { return }
        lists = events.calendars(for: .reminder)
            .filter(\.allowsContentModifications)
            .map { List(id: $0.calendarIdentifier, title: $0.title) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// Adds everything or, when something goes wrong, nothing.
    func add(_ items: [GroceryItem], to list: List) async throws(Problem) -> GroceryMerge {
        guard isAllowed else { throw .notAllowed }
        guard let calendar = events.calendar(withIdentifier: list.id) else {
            refresh()
            throw .listIsGone
        }
        let merge = GroceryMerge(adding: items, to: try await unfinished(in: calendar))
        do {
            for item in merge.new {
                let reminder = EKReminder(eventStore: events)
                reminder.calendar = calendar
                reminder.title = item.name.name
                reminder.notes = item.notes.joined(separator: "\n")
                try events.save(reminder, commit: false)
            }
            for update in merge.updates {
                guard let reminder = events.calendarItem(withIdentifier: update.id) as? EKReminder else { throw Problem.failed }
                reminder.notes = update.notes
                try events.save(reminder, commit: false)
            }
            try events.commit()
        } catch {
            events.reset()
            throw .failed
        }
        return merge
    }

    private func unfinished(in calendar: EKCalendar) async throws(Problem) -> [GroceryMerge.Reminder] {
        let unfinished = events.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [calendar])
        let found: [GroceryMerge.Reminder]? = await withCheckedContinuation { continuation in
            events.fetchReminders(matching: unfinished) { @Sendable reminders in
                continuation.resume(returning: reminders?.map {
                    GroceryMerge.Reminder(id: $0.calendarItemIdentifier, title: $0.title ?? "", notes: $0.notes)
                })
            }
        }
        guard let found else { throw .failed }
        return found
    }
}
