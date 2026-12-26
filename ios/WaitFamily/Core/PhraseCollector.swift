import Foundation

/// Words the recognizer heard, with where they fall in the audio in seconds. Until they are final, a later result
/// for the same audio replaces them.
struct HeardSpeech: Equatable, Sendable {
    var text: String
    var start: TimeInterval
    var end: TimeInterval
    var isFinal: Bool
}

/// Joins what the recognizer hears into whole phrases. The caller decides when the speaker has paused.
struct PhraseCollector {
    private var finished = ""
    private var current = ""
    private var latestEnd: TimeInterval = 0
    /// Audio before this belongs to a phrase that was already taken.
    private var takenThrough: TimeInterval = 0

    var phrase: String {
        [finished, current].joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether the last words may still be corrected.
    var isUnfinished: Bool { !current.isEmpty }

    /// Returns whether the phrase changed, which means someone is still speaking.
    mutating func add(_ speech: HeardSpeech) -> Bool {
        // The recognizer reports a phrase again once it is sure of it. Acting on that would repeat the command.
        guard speech.start >= takenThrough else { return false }
        let before = phrase
        if speech.isFinal {
            finished = [finished, speech.text].joined(separator: " ")
            current = ""
        } else {
            current = speech.text
        }
        latestEnd = max(latestEnd, speech.end)
        return phrase != before
    }

    /// The phrase so far, starting a new one.
    mutating func take() -> String {
        defer {
            finished = ""
            current = ""
            takenThrough = latestEnd
        }
        return phrase
    }
}
