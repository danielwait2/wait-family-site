import Foundation
import Testing
@testable import WaitFamily

struct VoiceCommandTests {
    @Test(arguments: [
        ("Next.", VoiceCommand.next), ("Okay, next step please", .next), ("go to the next step", .next), ("Next, next.", .next),
        ("Back", .back), ("Go back.", .back), ("previous step", .back),
        ("Step 3", .step(3)), ("go to step four", .step(4)), ("Step two.", .step(2)), ("step to", .step(2)),
        ("Ingredients", .showIngredients), ("show me the ingredients", .showIngredients),
        ("close", .hideIngredients), ("Hide the ingredients", .hideIngredients),
        ("Start timer", .startTimer(nil)), ("start the timer.", .startTimer(nil)),
        ("Start a 10-minute timer", .startTimer(.init(seconds: 600, label: "10 min"))),
        ("set a timer for five minutes", .startTimer(.init(seconds: 300, label: "5 min"))),
        ("start a 1.5 hour timer", .startTimer(.init(seconds: 5400, label: "1 hr 30 min"))),
    ])
    func understands(phrase: String, command: VoiceCommand) {
        #expect(VoiceCommand(phrase) == command)
    }

    @Test(arguments: [
        "", "Okay", "Next we need the butter", "What are we doing next week?", "I'll be right back", "step on it",
        "these ingredients are old", "is the timer done", "start a 1 1/2 hour timer", "start a 1½ hour timer",
        "start a 1 hour 30 minute timer", "start a few minute timer", "step 2 of 5", "next back",
    ])
    func ignoresOtherTalk(phrase: String) {
        #expect(VoiceCommand(phrase) == nil)
    }

    @Test func vocabularyIsUnderstood() {
        for phrase in VoiceCommand.vocabulary where !["step", "go to step", "set a timer"].contains(phrase) {
            #expect(VoiceCommand(phrase) != nil, "\(phrase)")
        }
    }
}

struct PhraseCollectorTests {
    /// `#expect` can't call a mutating function itself.
    private func hear(_ speech: HeardSpeech, in collector: inout PhraseCollector) -> Bool { collector.add(speech) }

    @Test func laterResultsReplaceEarlierOnes() {
        var collector = PhraseCollector()
        #expect(hear(.init(text: "Ne", start: 0, end: 0.3, isFinal: false), in: &collector))
        #expect(hear(.init(text: "Next", start: 0, end: 0.5, isFinal: false), in: &collector))
        #expect(!hear(.init(text: "Next", start: 0, end: 0.9, isFinal: false), in: &collector))
        #expect(collector.phrase == "Next")
    }

    @Test func aFinishedPartJoinsWhatFollows() {
        var collector = PhraseCollector()
        _ = collector.add(.init(text: "Next", start: 0, end: 0.5, isFinal: true))
        _ = collector.add(.init(text: "we need butter", start: 0.5, end: 2, isFinal: false))
        #expect(collector.take() == "Next we need butter")
    }

    @Test func aTakenPhraseIsNotHeardAgain() {
        var collector = PhraseCollector()
        _ = collector.add(.init(text: "Next", start: 0, end: 0.5, isFinal: false))
        #expect(collector.take() == "Next")
        #expect(!hear(.init(text: "Next.", start: 0, end: 0.5, isFinal: true), in: &collector))
        #expect(hear(.init(text: "Next", start: 1, end: 1.5, isFinal: false), in: &collector))
        #expect(collector.take() == "Next")
    }
}

/// Plays one script per call to `listen`. After its script a session fails with its problem, or waits to be cancelled.
private actor FakeListener: SpeechListener {
    struct Session {
        var phrases: [String] = []
        /// What the recognizer settles on for a phrase, when that isn't what it first heard.
        var corrections: [String: String] = [:]
        var problem: ListeningProblem?
        var becomesReady = true
    }

    private var sessions: [Session]
    private(set) var started = 0
    private(set) var open = 0
    private(set) var mostOpen = 0
    /// Makes the latest phrase final.
    private var finish: () async -> Void = {}

    init(_ sessions: [Session]) { self.sessions = sessions }

    func listen(
        onReady: @escaping @MainActor @Sendable () -> Void,
        onSpeech: @escaping @MainActor @Sendable (HeardSpeech) -> Void
    ) async throws(ListeningProblem) {
        started += 1
        open += 1
        mostOpen = max(mostOpen, open)
        defer { open -= 1 }
        let session = sessions.isEmpty ? Session() : sessions.removeFirst()
        if session.becomesReady { await onReady() }
        for (index, phrase) in session.phrases.enumerated() {
            let start = Double(index)
            finish = {
                await onSpeech(HeardSpeech(text: session.corrections[phrase] ?? phrase, start: start, end: start + 0.9, isFinal: true))
            }
            await onSpeech(HeardSpeech(text: phrase, start: start, end: start + 0.5, isFinal: false))
            try? await Task.sleep(for: .milliseconds(150))
        }
        if let problem = session.problem { throw problem }
        while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)) }
        // Letting go of the microphone takes a moment.
        await Task { try? await Task.sleep(for: .milliseconds(30)) }.value
    }

    func endPhrase() async { await finish() }
}

@MainActor
struct HandsFreeTests {
    private func make(_ listener: FakeListener) -> HandsFree {
        HandsFree(listener: listener, pause: .milliseconds(20), retryDelay: .milliseconds(20))
    }

    private func becomesTrue(_ condition: () async -> Bool) async -> Bool {
        for _ in 0..<200 {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    @Test func passesOnCommandsAndIgnoresTalk() async {
        let handsFree = make(FakeListener([.init(phrases: ["Next", "is that the butter", "Step 3"])]))
        var heard: [VoiceCommand] = []
        handsFree.onCommand = { heard.append($0) }
        #expect(handsFree.status == .off)
        handsFree.turnOn()
        #expect(await becomesTrue { heard.count == 2 })
        #expect(heard == [.next, .step(3)])
        #expect(handsFree.status == .listening)
        handsFree.turnOff()
        #expect(handsFree.status == .off)
    }

    /// The recognizer can stall on "next" partway through "next we need butter".
    @Test func waitsForTheFinalWords() async {
        let handsFree = make(FakeListener([.init(phrases: ["Next", "bag"], corrections: ["Next": "Next we need butter", "bag": "Back"])]))
        var heard: [VoiceCommand] = []
        handsFree.onCommand = { heard.append($0) }
        handsFree.turnOn()
        #expect(await becomesTrue { !heard.isEmpty })
        #expect(heard == [.back])
        handsFree.turnOff()
    }

    @Test func listensAgainAfterAnInterruption() async {
        let listener = FakeListener([.init(problem: .interrupted), .init(problem: .interrupted, becomesReady: false), .init(phrases: ["back"])])
        let handsFree = make(listener)
        var heard: [VoiceCommand] = []
        handsFree.onCommand = { heard.append($0) }
        handsFree.turnOn()
        #expect(await becomesTrue { heard == [.back] })
        #expect(await listener.started == 3)
        handsFree.turnOff()
    }

    @Test(arguments: [
        (ListeningProblem.notAllowed, ListeningProblem.notAllowed), (.needsDownload, .needsDownload), (.interrupted, .unavailable),
    ])
    func saysWhyItCouldNotStart(problem: ListeningProblem, shown: ListeningProblem) async {
        let handsFree = make(FakeListener([.init(problem: problem, becomesReady: false)]))
        handsFree.turnOn()
        #expect(await becomesTrue { handsFree.status == .failed(shown) })
        handsFree.turnOn()
        #expect(await becomesTrue { handsFree.status == .listening })
        handsFree.turnOff()
    }

    @Test func letsGoOfTheMicrophoneInTheBackground() async {
        let listener = FakeListener([])
        let handsFree = make(listener)
        handsFree.resume()
        #expect(handsFree.status == .off)
        handsFree.turnOn()
        #expect(await becomesTrue { handsFree.status == .listening })
        handsFree.suspend()
        #expect(handsFree.status == .paused)
        handsFree.resume()
        #expect(await becomesTrue { handsFree.status == .listening })
        #expect(await listener.mostOpen == 1)
        handsFree.turnOff()
        #expect(await becomesTrue { await listener.open == 0 })
    }
}
