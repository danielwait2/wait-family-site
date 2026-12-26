import Foundation

/// Scales the amount at the start of an ingredient line, matching client/src/lib/quantities.js.
/// It also reads "1 ½" and "1-1/2" as one and a half, and scales both parts of "1 cup + 3 tablespoons".
enum IngredientScaler {
    struct Line: Equatable, Sendable {
        /// The adjusted amount, or nil when the line is unchanged.
        let amount: String?
        let rest: String

        var text: String { (amount ?? "") + rest }
    }

    static func scale(_ line: String, by factor: Double) -> Line {
        let unchanged = Line(amount: nil, rest: line)
        guard factor != 1,
              let match = leadingQuantity.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let whole = Range(match.range, in: line),
              let lowRange = Range(match.range(at: 1), in: line),
              let low = number(from: String(line[lowRange]))
        else { return unchanged }

        let rest = scaleAddedAmount(in: String(line[whole.upperBound...]), by: factor)
        guard let separatorRange = Range(match.range(at: 2), in: line),
              let highRange = Range(match.range(at: 3), in: line),
              let high = number(from: String(line[highRange]))
        else { return Line(amount: format(low * factor), rest: rest) }

        let separator = line[separatorRange].trimmingCharacters(in: .whitespaces)
        if separator == "-", high < 1, low >= 1, low == low.rounded() {
            return Line(amount: format((low + high) * factor), rest: rest)
        }
        let joiner = separator == "to" ? " to " : "–"
        return Line(amount: format(low * factor) + joiner + format(high * factor), rest: rest)
    }

    /// Where the amount at the start of a line stops, or nil when the line doesn't start with one.
    static func amountEnd(in line: String) -> String.Index? {
        leadingQuantity.firstMatch(in: line, range: NSRange(line.startIndex..., in: line))
            .flatMap { Range($0.range, in: line)?.upperBound }
    }

    private static func scaleAddedAmount(in rest: String, by factor: Double) -> String {
        guard let plus = rest.range(of: #"\+\s*"#, options: .regularExpression) else { return rest }
        return rest[..<plus.upperBound] + scale(String(rest[plus.upperBound...]), by: factor).text
    }

    static func format(_ value: Double) -> String {
        guard value > 0 else { return "0" }
        if value >= 20 { return String(Int(value.rounded())) }
        var whole = Int(value)
        let remainder = value - Double(whole)
        var best = niceFractions[0]
        for candidate in niceFractions where abs(candidate.value - remainder) < abs(best.value - remainder) {
            best = candidate
        }
        if best.value == 1 { whole += 1 }
        if whole == 0 && best.glyph.isEmpty { return "⅛" }
        return (whole == 0 ? "" : String(whole)) + best.glyph
    }

    private static let glyphs: [Character: Double] = [
        "½": 1 / 2, "⅓": 1 / 3, "⅔": 2 / 3, "¼": 1 / 4, "¾": 3 / 4, "⅕": 1 / 5, "⅖": 2 / 5, "⅗": 3 / 5,
        "⅘": 4 / 5, "⅙": 1 / 6, "⅚": 5 / 6, "⅛": 1 / 8, "⅜": 3 / 8, "⅝": 5 / 8, "⅞": 7 / 8,
    ]

    private static let niceFractions: [(value: Double, glyph: String)] = [
        (0, ""), (1 / 8, "⅛"), (1 / 4, "¼"), (1 / 3, "⅓"), (3 / 8, "⅜"), (1 / 2, "½"),
        (5 / 8, "⅝"), (2 / 3, "⅔"), (3 / 4, "¾"), (7 / 8, "⅞"), (1, ""),
    ]

    private static let leadingQuantity: NSRegularExpression = {
        let glyph = "[" + String(glyphs.keys) + "]"
        let slash = #"\s*[/⁄]\s*"#
        let number = #"(?:[0-9]+\s+[0-9]+"# + slash + #"[0-9]+|[0-9]+"# + slash + #"[0-9]+|(?:[0-9]+\s*)?"#
            + glyph + #"|[0-9]+(?:\.[0-9]+)?)"#
        let pattern = "^(" + number + #")(?:(\s*(?:-|–|to)\s*)("# + number + "))?"
        // The pattern is fixed and covered by tests, so it can't fail at run time.
        return try! NSRegularExpression(pattern: pattern)
    }()

    private static func number(from token: String) -> Double? {
        let text = token.trimmingCharacters(in: .whitespaces)
        if let last = text.last, let fraction = glyphs[last] {
            let whole = text.dropLast().trimmingCharacters(in: .whitespaces)
            return (Double(whole) ?? 0) + fraction
        }
        let parts = text.split(whereSeparator: { $0 == "/" || $0 == "⁄" })
        guard parts.count == 2 else { return Double(text) }
        let top = parts[0].split(whereSeparator: \.isWhitespace).compactMap { Double($0) }
        guard let bottom = Double(parts[1].trimmingCharacters(in: .whitespaces)), bottom > 0,
              let numerator = top.last
        else { return nil }
        return (top.count == 2 ? top[0] : 0) + numerator / bottom
    }
}
