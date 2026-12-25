import Foundation

enum RecipeCategory: String, CaseIterable, Identifiable, Sendable {
    case breakfast, lunch, dinner, dessert, salad, side, snack, beverage, appetizer, other

    var id: String { rawValue }

    var label: String { self == .side ? "Side Dish" : rawValue.capitalized }

    static func label(for value: String) -> String {
        RecipeCategory(rawValue: value)?.label ?? value.capitalized
    }
}
