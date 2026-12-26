@preconcurrency import AVFoundation
import Speech

/// Reads commands out of audio with the phone's own dictation model. `SpeechAnalyzer` has no server to fall back to,
/// so the audio can't leave the phone.
struct SpeechReader {
    let analyzer: SpeechAnalyzer
    let format: AVAudioFormat
    private let transcriber: DictationTranscriber

    /// Downloads the speech model the first time, if the phone doesn't have it yet.
    init() async throws(ListeningProblem) {
        // The commands are in English, whatever language the phone uses.
        let isEnglish = Locale.current.language.languageCode == .english
        let wanted = isEnglish ? Locale.current : Locale(identifier: "en_US")
        var locale = await DictationTranscriber.supportedLocale(equivalentTo: wanted)
        if locale == nil { locale = await DictationTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en_US")) }
        guard let locale else { throw .unavailable }
        transcriber = DictationTranscriber(
            locale: locale,
            contentHints: [.farField],
            transcriptionOptions: [],
            reportingOptions: [.volatileResults, .frequentFinalization],
            attributeOptions: []
        )
        do {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await request.downloadAndInstall()
            }
        } catch {
            throw .needsDownload
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw .unavailable
        }
        self.format = format
        analyzer = SpeechAnalyzer(modules: [transcriber])
        do {
            let context = AnalysisContext()
            context.contextualStrings[.general] = VoiceCommand.vocabulary
            try await analyzer.setContext(context)
            try await analyzer.prepareToAnalyze(in: format)
        } catch {
            throw .unavailable
        }
    }

    /// Passes on everything heard in the audio until it ends or the task is cancelled.
    func read(_ audio: AsyncStream<AnalyzerInput>, onSpeech: @MainActor @Sendable (HeardSpeech) -> Void) async throws {
        try await withTaskCancellationHandler {
            try await analyzer.start(inputSequence: audio)
            for try await result in transcriber.results {
                await onSpeech(HeardSpeech(
                    text: String(result.text.characters),
                    start: result.range.start.seconds,
                    end: result.range.end.seconds,
                    isFinal: result.isFinal
                ))
            }
        } onCancel: {
            Task { [analyzer] in await analyzer.cancelAndFinishNow() }
        }
    }
}

/// Converts microphone audio to the recognizer's format, which ignores any other. Only the audio thread uses it.
final class BufferConverter: @unchecked Sendable {
    private var converter: AVAudioConverter

    init?(from source: AVAudioFormat, to target: AVAudioFormat) {
        guard let converter = Self.converter(from: source, to: target) else { return nil }
        self.converter = converter
    }

    private static func converter(from source: AVAudioFormat, to target: AVAudioFormat) -> AVAudioConverter? {
        let converter = AVAudioConverter(from: source, to: target)
        converter?.primeMethod = .none // Keeps the timing exact.
        return converter
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        // Audio can arrive in another format than the microphone had before it started, and converting that fails.
        if buffer.format != converter.inputFormat {
            guard let matching = Self.converter(from: buffer.format, to: converter.outputFormat) else { return nil }
            converter = matching
        }
        let ratio = converter.outputFormat.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 16
        guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else { return nil }
        nonisolated(unsafe) var remaining: AVAudioPCMBuffer? = buffer
        let status = converter.convert(to: output, error: nil) { _, inputStatus in
            inputStatus.pointee = remaining == nil ? .noDataNow : .haveData
            defer { remaining = nil }
            return remaining
        }
        return status == .error || output.frameLength == 0 ? nil : output
    }
}
