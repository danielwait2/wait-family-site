@preconcurrency import AVFoundation
import Speech

/// The microphone as a stream of audio for the speech recognizer. Audio is handed over and never kept.
final class Microphone {
    private let engine = AVAudioEngine()
    private let session = AVAudioSession.sharedInstance()

    /// The stream ends when a call, another app or a headset change takes the microphone away.
    func start(format: AVAudioFormat) throws -> AsyncStream<AnalyzerInput> {
        // Mixing keeps the cook's music playing.
        try session.setCategory(.playAndRecord, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try session.setActive(true)

        let input = engine.inputNode
        let source = input.outputFormat(forBus: 0)
        // Installing a tap without a working microphone crashes.
        guard source.sampleRate > 0, source.channelCount > 0, let converter = BufferConverter(from: source, to: format) else {
            throw ListeningProblem.unavailable
        }
        let (stream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        Self.tap(input, source, converter, continuation)
        Self.endOnInterruption(of: engine, continuation)
        engine.prepare()
        try engine.start()
        return stream
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    // Static, so the block doesn't inherit an actor. The system calls it on an audio thread.
    private static func tap(
        _ input: AVAudioInputNode, _ format: AVAudioFormat, _ converter: BufferConverter,
        _ continuation: AsyncStream<AnalyzerInput>.Continuation
    ) {
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { @Sendable buffer, _ in
            if let converted = converter.convert(buffer) { continuation.yield(AnalyzerInput(buffer: converted)) }
        }
    }

    private static func endOnInterruption(of engine: AVAudioEngine, _ continuation: AsyncStream<AnalyzerInput>.Continuation) {
        let center = NotificationCenter.default
        let watchers = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { @Sendable note in
                let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                if type == AVAudioSession.InterruptionType.began.rawValue { continuation.finish() }
            },
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { @Sendable _ in
                continuation.finish()
            },
            center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { @Sendable _ in
                continuation.finish()
            },
        ]
        let observers = Observers(tokens: watchers)
        continuation.onTermination = { _ in observers.remove() }
    }
}

private struct Observers: @unchecked Sendable {
    let tokens: [any NSObjectProtocol]
    func remove() { tokens.forEach(NotificationCenter.default.removeObserver) }
}
