import AVFoundation
import Foundation

@MainActor
final class SpeechPlayer {
    private var synthesizer: AVSpeechSynthesizer?
    private let naturalRenderer = NaturalSpeechRenderer()
    private var clipPlayback: AVAudioPlayer?
    private var speechTask: Task<Void, Never>?
    private struct CloudQuestion: Equatable, Sendable {
        let request: OpenAISpeechRequest
        let connection: OpenAISpeechConnection
    }
    private var prefetched: (question: CloudQuestion, task: Task<Data, Error>)?
    private var lastClip: (question: CloudQuestion, data: Data)?
    private var cloudFailure: (connection: OpenAISpeechConnection, retryAfter: TimeInterval)?
    private var sessionActive = false
    private var observers: [NSObjectProtocol] = []
    private let silentTestMode: Bool
    var onRequest: ((String) -> Void)?
    var onError: ((String) -> Void)?
    var onInterruption: (() -> Void)?
    var onNaturalPlayback: ((Float) -> Void)?
    var onOpenAIPlayback: (() -> Void)?

    init(silentTestMode: Bool = false) {
        self.silentTestMode = silentTestMode
        guard !silentTestMode else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if type == AVAudioSession.InterruptionType.began.rawValue {
                Task { @MainActor [weak self] in self?.stop(); self?.onInterruption?() }
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                Task { @MainActor [weak self] in self?.stop(); self?.onInterruption?() }
            }
        })
    }
    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }

    func prepareNaturalVoice(_ voice: NaturalVoice) {
        guard !silentTestMode else { return }
        Task(priority: .utility) { [naturalRenderer] in try? await naturalRenderer.prepare(voice: voice) }
    }

    func speak(_ text: String, voice: AVSpeechSynthesisVoice?, preferences: PracticePreferences,
               natural: NaturalVoice? = nil, upcoming: String? = nil) {
        onRequest?(text)
        guard !silentTestMode else { return }
        cancelSpeech()
        prefetched?.task.cancel()
        prefetched = nil
        if let natural {
            speechTask = Task { [weak self, naturalRenderer] in
                do {
                    let clip = try await naturalRenderer.render(text, voice: natural)
                    try Task.checkCancellation()
                    guard let self else { return }
                    let rate = try self.playClip(clip, volume: preferences.speechVolume, rate: preferences.clipPlaybackRate)
                    self.onNaturalPlayback?(rate)
                    if let upcoming {
                        _ = try? await naturalRenderer.render(upcoming, voice: natural)
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.stop()
                    self?.onError?("The natural voice couldn't play. Tap Repeat to try again, or choose an Apple voice in Settings.")
                }
            }
            return
        }
        speakApple(text, voice: voice, preferences: preferences)
    }

    func speakOpenAI(_ request: OpenAISpeechRequest, upcoming: OpenAISpeechRequest?, connection: OpenAISpeechConnection,
                     fallback: AVSpeechSynthesisVoice?, preferences: PracticePreferences, preview: Bool) {
        onRequest?(request.input)
        guard !silentTestMode else { return }
        cancelSpeech()
        let question = CloudQuestion(request: request, connection: connection)
        let next = upcoming.map { CloudQuestion(request: $0, connection: connection) }
        let ready = prefetched.flatMap { $0.question == question ? $0.task : nil }
        if ready != nil {
            prefetched = nil
        } else if prefetched?.question != next {
            prefetched?.task.cancel()
            prefetched = nil
        }
        if !preview, let cloudFailure, cloudFailure.connection == connection,
           ProcessInfo.processInfo.systemUptime < cloudFailure.retryAfter {
            onError?("Using an Apple voice while OpenAI speech reconnects.")
            speakApple(request.input, voice: fallback, preferences: preferences)
            return
        }
        speechTask = Task { [weak self] in
            do {
                let data: Data
                if let clip = self?.lastClip, clip.question == question {
                    data = clip.data
                } else if let ready {
                    data = try await withTaskCancellationHandler(operation: { try await ready.value },
                                                                 onCancel: { ready.cancel() })
                } else {
                    data = try await OpenAISpeechClient.audio(for: request, using: connection)
                }
                try Task.checkCancellation()
                guard let self else { return }
                let rate = Float(max(0.5, 1 + (min(0.65, max(0.20, preferences.speechRate)) - 0.48) * 2))
                _ = try self.playClip(data, volume: preferences.speechVolume, rate: rate)
                self.lastClip = (question, data)
                self.cloudFailure = nil
                self.onOpenAIPlayback?()
                if let next, next != question, self.prefetched == nil {
                    self.prefetched = (next, Task(priority: .utility) {
                        try await OpenAISpeechClient.audio(for: next.request, using: next.connection)
                    })
                }
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.stop()
                self.cloudFailure = (connection, ProcessInfo.processInfo.systemUptime + 15)
                if preview {
                    self.onError?((error as? OpenAISpeechClient.Failure)?.error
                                  ?? "Couldn't play the OpenAI voice. Check your speech server connection.")
                } else {
                    self.onError?("OpenAI speech is unavailable. Using an Apple voice.")
                    self.speakApple(request.input, voice: fallback, preferences: preferences)
                }
            }
        }
    }

    private func playClip(_ data: Data, volume: Double, rate: Float) throws -> Float {
        let player = try AVAudioPlayer(data: data)
        try activateSession()
        player.volume = Float(min(1, max(0, volume)))
        player.enableRate = true
        guard player.prepareToPlay() else { throw PlaybackError.unavailable }
        player.rate = rate
        guard player.play() else { throw PlaybackError.unavailable }
        clipPlayback = player
        return player.rate
    }

    private func speakApple(_ text: String, voice: AVSpeechSynthesisVoice?, preferences: PracticePreferences) {
        if synthesizer == nil {
            synthesizer = AVSpeechSynthesizer()
            synthesizer?.usesApplicationAudioSession = true
        }
        do {
            try activateSession()
            let utterance = AVSpeechUtterance(string: text + "?")
            utterance.voice = voice
            utterance.rate = Float(min(0.65, max(0.20, preferences.speechRate)))
            utterance.volume = Float(min(1, max(0, preferences.speechVolume)))
            utterance.preUtteranceDelay = 0
            utterance.postUtteranceDelay = 0
            synthesizer?.speak(utterance)
        } catch {
            sessionActive = false
            onError?("Speech could not start. Check your audio output, then tap Repeat.")
        }
    }

    private enum PlaybackError: Error { case unavailable }

    private func activateSession() throws {
        guard !sessionActive else { return }
        try AppAudioSession.acquire("speech")
        sessionActive = true
    }

    private func cancelSpeech() {
        speechTask?.cancel()
        speechTask = nil
        clipPlayback?.stop()
        clipPlayback = nil
        synthesizer?.stopSpeaking(at: .immediate)
    }

    func stop() {
        cancelSpeech()
        prefetched?.task.cancel()
        prefetched = nil
        lastClip = nil
        if sessionActive {
            AppAudioSession.release("speech")
            sessionActive = false
        }
    }
}
