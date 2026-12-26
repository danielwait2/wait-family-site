import Foundation

/// Something a cook can say in hands-free cook mode.
enum VoiceCommand: Equatable, Sendable {
    case next
    case back
    /// A step by its number on screen, starting at 1.
    case step(Int)
    /// The length when one was said, such as "start a 10 minute timer".
    case startTimer(StepTimers.Duration?)
    case showIngredients
    case hideIngredients

    /// Words the speech recognizer should expect.
    static let vocabulary = [
        "next", "next step", "back", "go back", "previous step", "step", "go to step",
        "start timer", "start the timer", "set a timer", "ingredients", "show ingredients", "close ingredients",
    ]

    /// Only a phrase that is a command from start to end counts, so ordinary talk in the kitchen doesn't turn the page.
    init?(_ phrase: String) {
        var words = Self.normalize(phrase)
        // "Next, next" is someone saying it again before the page turned.
        if let match = words.wholeMatch(of: /(.+?)(?: \1)+/) { words = String(match.1) }
        if words.wholeMatch(of: /(?:(?:go to |show |show me )?(?:the )?)?next(?: step| one)?|go next/) != nil {
            self = .next
        } else if words.wholeMatch(of: /(?:go )?back(?: (?:a|one) step)?|(?:go to |show |show me )?(?:the )?previous(?: step| one)?/) != nil {
            self = .back
        } else if let match = words.wholeMatch(of: /(?:go to |go back to |back to |show |show me )?step (?:number )?(\w+)/),
                  let number = Self.stepNumber(String(match.1)) {
            self = .step(number)
        } else if words.wholeMatch(of: /(?:show |show me |open )?(?:the )?ingredients?(?: list)?/) != nil {
            self = .showIngredients
        } else if words.wholeMatch(of: /(?:close|hide)(?: (?:the )?ingredients?(?: list)?)?/) != nil {
            self = .hideIngredients
        } else if words.wholeMatch(of: /(?:start|set) (?:a |the )?timer/) != nil {
            self = .startTimer(nil)
        } else if let match = words.wholeMatch(
            of: /(?:start|set) (?:a |an |the )?(?:timer for )?(\w+(?:\.\d+)?) (hours?|minutes?|mins?|seconds?)(?: timer)?/
        ), let duration = Self.duration(String(match.1), String(match.2)) {
            self = .startTimer(duration)
        } else {
            return nil
        }
    }

    /// Lowercase words with single spaces, without punctuation or the "okay" and "please" around a command.
    private static func normalize(_ phrase: String) -> String {
        let plain = phrase.lowercased()
            .replacing(/[.,](?!\d)|[^\w\s.,\/½¼¾⅓⅔]/, with: " ")
            .split(whereSeparator: \.isWhitespace)
        let fillers: Set<Substring> = ["ok", "okay", "um", "uh", "hey", "please", "now"]
        return plain.trimmingPrefix(while: fillers.contains).reversed()
            .trimmingPrefix(while: fillers.contains).reversed()
            .joined(separator: " ")
    }

    private static let numberWords = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "eleven": 11, "twelve": 12, "fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60,
    ]

    private static func stepNumber(_ word: String) -> Int? {
        // "Step two" and "step four" are often written down this way.
        let soundsLike = ["to": 2, "too": 2, "for": 4]
        return Int(word) ?? numberWords[word] ?? soundsLike[word]
    }

    private static func duration(_ amount: String, _ unit: String) -> StepTimers.Duration? {
        let number = ["a", "an"].contains(amount) ? "1" : numberWords[amount].map(String.init) ?? amount
        guard Double(number) != nil else { return nil }
        return StepTimers.durations(in: "\(number) \(unit)").first
    }
}
