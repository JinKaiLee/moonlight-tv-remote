import AVFoundation
import Foundation

@MainActor
final class SpeechPlayer {
    private var synthesizer: AVSpeechSynthesizer?
    private var sessionActive = false
    private var observers: [NSObjectProtocol] = []
    private let silentTestMode: Bool
    var onRequest: ((String) -> Void)?
    var onError: ((String) -> Void)?
    var onInterruption: (() -> Void)?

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

    func speak(_ text: String, preferences: PracticePreferences) {
        onRequest?(text)
        guard !silentTestMode else { return }
        if synthesizer == nil {
            synthesizer = AVSpeechSynthesizer()
            synthesizer?.usesApplicationAudioSession = true
        }
        synthesizer?.stopSpeaking(at: .immediate)
        do {
            if !sessionActive {
                let audio = AVAudioSession.sharedInstance()
                // Playback follows the selected speaker, AirPods, wired or Bluetooth output.
                // No microphone, recording session, or forced speaker override is used.
                try audio.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
                try audio.setActive(true)
                sessionActive = true
            }
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = AVSpeechSynthesisVoice(identifier: preferences.voiceIdentifier)
                ?? AVSpeechSynthesisVoice(language: "en-US")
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
    func stop() {
        synthesizer?.stopSpeaking(at: .immediate)
        if sessionActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            sessionActive = false
        }
    }
}
