import Foundation

/// Finds the times written in a step, such as "20 to 25 minutes", matching client/src/lib/timers.js.
enum StepTimers {
    struct Duration: Hashable, Sendable {
        let seconds: Int
        /// The time as a timer's name, such as "20 min".
        let label: String
    }

    enum Part: Equatable, Sendable {
        case text(String)
        case time(String, Duration)
    }

    /// Splits a step into plain text and times. A range starts at its low end so you check early.
    static func split(_ step: String) -> [Part] {
        var parts: [Part] = []
        var position = step.startIndex
        for match in pattern.matches(in: step, range: NSRange(step.startIndex..., in: step)) {
            guard let whole = Range(match.range, in: step),
                  let amountRange = Range(match.range(at: 1), in: step), let amount = Double(step[amountRange]),
                  let unitRange = Range(match.range(at: 2), in: step),
                  let unit = unitSeconds[step[unitRange].lowercased().prefix(1).description]
            else { continue }
            let exact = (amount * unit).rounded()
            guard (1...24 * 3600).contains(exact) else { continue }
            if position < whole.lowerBound { parts.append(.text(String(step[position..<whole.lowerBound]))) }
            parts.append(.time(String(step[whole]), Duration(seconds: Int(exact), label: label(Int(exact)))))
            position = whole.upperBound
        }
        if position < step.endIndex { parts.append(.text(String(step[position...]))) }
        return parts
    }

    /// Each different time in a step, in order.
    static func durations(in step: String) -> [Duration] {
        var seen = Set<Duration>()
        return split(step).compactMap { part in
            guard case .time(_, let duration) = part, seen.insert(duration).inserted else { return nil }
            return duration
        }
    }

    private static func label(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) sec" }
        if seconds < 3600, seconds % 60 != 0 { return "\(seconds / 60) min \(seconds % 60) sec" }
        return RecipeFormat.hoursAndMinutes(Int((Double(seconds) / 60).rounded()))
    }

    private static let unitSeconds: [String: Double] = ["h": 3600, "m": 60, "s": 1]

    // The pattern is fixed and covered by tests, so it can't fail at run time.
    private static let pattern = try! NSRegularExpression(
        pattern: #"([0-9]+(?:\.[0-9]+)?)(?:\s*(?:-|–|to)\s*[0-9]+(?:\.[0-9]+)?)?\s*(?:more\s+)?(hours?|hrs?|minutes?|mins?|seconds?|secs?)\b"#,
        options: .caseInsensitive
    )
}
