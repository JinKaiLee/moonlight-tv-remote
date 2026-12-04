import AVFoundation
import Foundation

@MainActor
final class SpeechPlayer {
    private var synthesizer: AVSpeechSynthesizer?
    private let naturalRenderer = NaturalSpeechRenderer()
    private var naturalPlayback: AVAudioPlayer?
    private var speechTask: Task<Void, Never>?
    private var sessionActive = false
    private var observers: [NSObjectProtocol] = []
    private let silentTestMode: Bool
    var onRequest: ((String) -> Void)?
    var onError: ((String) -> Void)?
    var onInterruption: (() -> Void)?
    var onNaturalPlayback: (() -> Void)?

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

    func prepareNaturalVoice() {
        guard !silentTestMode else { return }
        Task(priority: .utility) { [naturalRenderer] in try? await naturalRenderer.prepare() }
    }

    func speak(_ text: String, voice: AVSpeechSynthesisVoice?, preferences: PracticePreferences,
               natural: NaturalVoice? = nil, upcoming: String? = nil) {
        onRequest?(text)
        guard !silentTestMode else { return }
        cancelSpeech()
        if let natural {
            speechTask = Task { [weak self, naturalRenderer] in
                do {
                    let data = try await naturalRenderer.render(text, voice: natural, rate: preferences.speechRate)
                    try Task.checkCancellation()
                    guard let self else { return }
                    let player = try AVAudioPlayer(data: data)
                    try self.activateSession()
                    player.volume = Float(min(1, max(0, preferences.speechVolume)))
                    guard player.play() else { throw PlaybackError.unavailable }
                    self.naturalPlayback = player
                    self.onNaturalPlayback?()
                    if let upcoming {
                        _ = try? await naturalRenderer.render(upcoming, voice: natural, rate: preferences.speechRate)
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.stop()
                    self?.onError?("The natural voice couldn't play. Tap Repeat to try again, or choose an Apple voice in Settings.")
                }
            }
            return
        }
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
        naturalPlayback?.stop()
        naturalPlayback = nil
        synthesizer?.stopSpeaking(at: .immediate)
    }

    func stop() {
        cancelSpeech()
        if sessionActive {
            AppAudioSession.release("speech")
            sessionActive = false
        }
    }
}
