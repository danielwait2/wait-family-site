import AVFoundation
import Speech

/// Hears cooking commands through the microphone.
actor MicrophoneListener: SpeechListener {
    private var analyzer: SpeechAnalyzer?

    func listen(
        onReady: @escaping @MainActor @Sendable () -> Void,
        onSpeech: @escaping @MainActor @Sendable (HeardSpeech) -> Void
    ) async throws(ListeningProblem) {
        guard await AVAudioApplication.requestRecordPermission() else { throw .notAllowed }
        let reader = try await SpeechReader()
        guard !Task.isCancelled else { return }
        analyzer = reader.analyzer
        defer { analyzer = nil }

        let microphone = Microphone()
        defer { microphone.stop() }
        do {
            let audio = try microphone.start(format: reader.format)
            await onReady()
            // Reading goes on until the analyzer is told that the audio has ended.
            let (relay, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
            let feed = Task { [analyzer = reader.analyzer] in
                for await input in audio { continuation.yield(input) }
                continuation.finish()
                await analyzer.cancelAndFinishNow()
            }
            defer { feed.cancel() }
            try await reader.read(relay, onSpeech: onSpeech)
        } catch {
            if !Task.isCancelled { throw .interrupted }
        }
        if !Task.isCancelled { throw .interrupted }
    }

    func endPhrase() async {
        try? await analyzer?.finalize(through: nil)
    }
}

extension SpeechListener where Self == MicrophoneListener {
    /// The microphone, or in debug builds the phrases in `WAIT_FAMILY_FAKE_SPEECH`.
    static var forCooking: any SpeechListener {
        #if DEBUG
        if let script = ProcessInfo.processInfo.environment["WAIT_FAMILY_FAKE_SPEECH"] {
            return ScriptedListener(phrases: script.split(separator: "|").map(String.init))
        }
        #endif
        return MicrophoneListener()
    }
}

#if DEBUG
/// Says a list of phrases, for tests in the simulator, where speech recognition doesn't run.
private struct ScriptedListener: SpeechListener {
    let phrases: [String]

    func listen(
        onReady: @escaping @MainActor @Sendable () -> Void,
        onSpeech: @escaping @MainActor @Sendable (HeardSpeech) -> Void
    ) async throws(ListeningProblem) {
        await onReady()
        for (index, phrase) in phrases.enumerated() {
            try? await Task.sleep(for: .seconds(5))
            if Task.isCancelled { return }
            await onSpeech(HeardSpeech(text: phrase, start: Double(index), end: Double(index) + 0.9, isFinal: true))
        }
        while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)) }
    }

    func endPhrase() async {}
}
#endif
