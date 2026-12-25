import Foundation
import Observation

/// Which ingredients and steps are checked off in each recipe, remembered between launches.
@MainActor
@Observable
final class CookProgress {
    enum List: String, Codable, Sendable { case ingredients, steps }

    /// Checked lines by position. The text is kept too, so a check doesn't move to another line when a recipe is edited.
    private typealias Checks = [String: [Int: String]]

    private var checks: [Int: Checks]
    private let defaults: UserDefaults
    private static let key = "cookProgress"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        checks = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Int: Checks].self, from: $0) } ?? [:]
    }

    func isChecked(_ index: Int, in list: List, of recipe: Recipe) -> Bool {
        let lines = Self.lines(list, of: recipe)
        guard lines.indices.contains(index) else { return false }
        return checks[recipe.id]?[list.rawValue]?[index] == lines[index]
    }

    func setChecked(_ isChecked: Bool, _ index: Int, in list: List, of recipe: Recipe) {
        let lines = Self.lines(list, of: recipe)
        guard lines.indices.contains(index) else { return }
        checks[recipe.id, default: [:]][list.rawValue, default: [:]][index] = isChecked ? lines[index] : nil
        persist()
    }

    func toggle(_ index: Int, in list: List, of recipe: Recipe) {
        setChecked(!isChecked(index, in: list, of: recipe), index, in: list, of: recipe)
    }

    func hasChecks(in recipe: Recipe) -> Bool {
        [List.ingredients, .steps].contains { list in
            Self.lines(list, of: recipe).indices.contains { isChecked($0, in: list, of: recipe) }
        }
    }

    /// Where cooking picks up: the first step not checked off, or the start when they all are.
    func nextStep(in recipe: Recipe) -> Int {
        recipe.steps.indices.first { !isChecked($0, in: .steps, of: recipe) } ?? 0
    }

    func clear(_ recipe: Recipe) {
        checks[recipe.id] = nil
        persist()
    }

    private func persist() {
        defaults.set(try? JSONEncoder().encode(checks), forKey: Self.key)
    }

    private static func lines(_ list: List, of recipe: Recipe) -> [String] {
        list == .ingredients ? recipe.ingredients : recipe.steps
    }
}
