import Foundation
import Observation

enum ListeningProblem: Error, Equatable {
    /// The microphone is turned off for the app.
    case notAllowed
    /// The phone has to download speech recognition first and couldn't.
    case needsDownload
    /// This phone can't recognize speech or has no microphone.
    case unavailable
    /// A call or another app took the microphone, or the microphone changed.
    case interrupted
}

/// Turns speech into text on the phone.
protocol SpeechListener: Sendable {
    /// Listens until the task is cancelled, and has let go of the microphone by the time it returns.
    func listen(
        onReady: @escaping @MainActor @Sendable () -> Void,
        onSpeech: @escaping @MainActor @Sendable (HeardSpeech) -> Void
    ) async throws(ListeningProblem)
    /// Makes the words so far final, taking in all the audio up to now, and starts a new phrase.
    func endPhrase() async
}

/// Listens for cooking commands while it is on.
@MainActor
@Observable
final class HandsFree {
    enum Status: Equatable {
        case off
        case preparing
        case listening
        /// Something else has the microphone. Listening starts again by itself.
        case paused
        case failed(ListeningProblem)
    }

    private(set) var status = Status.off

    @ObservationIgnored var onCommand: (VoiceCommand) -> Void = { _ in }

    private let listener: SpeechListener
    /// How long a pause ends a phrase. Shorter reacts to the "next" in "next we need butter".
    private let pause: Duration
    private let retryDelay: Duration
    private var isOn = false
    private var collector = PhraseCollector()
    /// Whether the phrase so far is being made final.
    private var isEndingPhrase = false
    private var hasListened = false
    private var session: Task<Void, Never>?
    /// The last session, kept until the next one starts because it may still be letting go of the microphone.
    private var previous: Task<Void, Never>?
    private var pauseTimer: Task<Void, Never>?

    init(listener: SpeechListener, pause: Duration = .milliseconds(700), retryDelay: Duration = .seconds(2)) {
        self.listener = listener
        self.pause = pause
        self.retryDelay = retryDelay
    }

    func turnOn() {
        isOn = true
        start()
    }

    func turnOff() {
        isOn = false
        stop()
        status = .off
    }

    /// Lets go of the microphone while the app isn't on screen.
    func suspend() {
        guard isOn else { return }
        stop()
        status = .paused
    }

    func resume() {
        guard isOn, session == nil else { return }
        start()
    }

    private func start() {
        stop()
        status = .preparing
        hasListened = false
        session = Task { [previous] in
            // Two sessions can't share the microphone.
            await previous?.value
            await run()
        }
    }

    private func stop() {
        pauseTimer?.cancel()
        guard let session else { return }
        session.cancel()
        previous = session
        self.session = nil
    }

    private func run() async {
        while !Task.isCancelled {
            collector = PhraseCollector()
            isEndingPhrase = false
            do throws(ListeningProblem) {
                try await listener.listen(
                    onReady: { [weak self] in
                        self?.hasListened = true
                        self?.status = .listening
                    },
                    onSpeech: { [weak self] in self?.heard($0) }
                )
                return
            } catch {
                pauseTimer?.cancel()
                guard !Task.isCancelled else { return }
                guard error == .interrupted, hasListened else {
                    status = .failed(error == .interrupted ? .unavailable : error)
                    session = nil
                    return
                }
                status = .paused
                try? await Task.sleep(for: retryDelay)
            }
        }
    }

    private func heard(_ speech: HeardSpeech) {
        guard status == .listening, collector.add(speech), !isEndingPhrase else { return }
        pauseTimer?.cancel()
        pauseTimer = Task {
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            // The recognizer can fall behind and show only "next" while someone is saying "next we need butter".
            isEndingPhrase = true
            await listener.endPhrase()
            // The final words can arrive just after.
            for _ in 0..<20 where collector.isUnfinished && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(20))
            }
            guard !Task.isCancelled else { return }
            isEndingPhrase = false
            if let command = VoiceCommand(collector.take()) { onCommand(command) }
        }
    }
}
