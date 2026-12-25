import Foundation

enum RecipeFormat {
    static func minutes(_ minutes: Int) -> String {
        guard minutes > 0 else { return "" }
        if minutes >= 24 * 60 {
            let days = Int((Double(minutes) / (24 * 60)).rounded())
            return "\(days) \(days == 1 ? "day" : "days")"
        }
        return hoursAndMinutes(minutes)
    }

    static func hoursAndMinutes(_ minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) hr" : "\(hours) hr \(rest) min"
    }

    /// Lines like "For the sauce:" are section headings, not something to measure.
    static func isIngredientHeading(_ line: String) -> Bool {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasSuffix(":"), line.count <= 48, let first = text.first else { return false }
        return !first.isNumber
    }
}
