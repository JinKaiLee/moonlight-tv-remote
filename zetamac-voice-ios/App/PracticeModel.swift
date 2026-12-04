import AVFoundation
import Combine
import Foundation
import SwiftUI

struct InstalledVoice: Identifiable {
    let id: String
    let name: String
    let language: String
}

@MainActor
final class PracticeModel: ObservableObject {
    @AppStorage("zetamac.preferences.v1") private var archivedPreferences = Data()
    @Published var preferences = PracticePreferences() {
        didSet {
            if let data = try? JSONEncoder().encode(preferences) { archivedPreferences = data }
        }
    }
    @Published private(set) var session: PracticeSession?
    @Published private(set) var answer = ""
    @Published private(set) var remainingSeconds = 120
    @Published private(set) var speechRequestCount = 0
    @Published var speechError: String?
    @Published var configurationError: String?
    let voices: [InstalledVoice]
    let isUITesting: Bool
    private let speech: SpeechPlayer
    private var random = SystemRandomNumberGenerator()
    private var timer: Timer?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        let testing = arguments.contains("-ui-testing")
        isUITesting = testing
        speech = SpeechPlayer(silentTestMode: testing)
        voices = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted { ($0.language, $0.name, $0.identifier) < ($1.language, $1.name, $1.identifier) }
            .map { InstalledVoice(id: $0.identifier, name: $0.name, language: $0.language) }
        if arguments.contains("-reset-preferences") { archivedPreferences = Data() }
        if let saved = try? JSONDecoder().decode(PracticePreferences.self, from: archivedPreferences) {
            preferences = saved
        }
        if isUITesting && arguments.contains("-single-question") {
            var test = PracticePreferences()
            test.rules = [.init(operation: .addition, firstMinimum: 1, firstMaximum: 1, secondMinimum: 1, secondMaximum: 1)]
            if let position = arguments.firstIndex(of: "-test-duration"), arguments.indices.contains(position + 1),
               let duration = Int(arguments[position + 1]) { test.durationSeconds = duration }
            preferences = test
        }
        speech.onRequest = { [weak self] _ in self?.speechRequestCount += 1 }
        speech.onError = { [weak self] message in self?.speechError = message }
        speech.onInterruption = { [weak self] in self?.pause() }
    }
    deinit { timer?.invalidate() }

    var selectedVoiceName: String { voices.first(where: { $0.id == preferences.voiceIdentifier })?.name ?? "System default" }
    var phase: SessionPhase { session?.phase ?? .ready }
    var score: Int { session?.score ?? 0 }
    var countdown: String { String(format: "%d:%02d", remainingSeconds / 60, remainingSeconds % 60) }

    func start() {
        do {
            var next = try PracticeSession(preferences: preferences)
            try next.start(at: now, using: &random)
            speech.stop()
            answer = ""
            speechError = nil
            configurationError = nil
            session = next
            remainingSeconds = preferences.durationSeconds
            startTimer()
            speakNewQuestion()
        } catch { configurationError = preferences.validationMessages.first ?? "Check your practice settings." }
    }
    func updateAnswer(_ input: String) {
        guard phase == .running else { return }
        answer = String(input.compactMap { character -> Character? in
            guard let digit = character.wholeNumberValue, (0...9).contains(digit) else { return nil }
            return Character(String(digit))
        }.prefix(12))
        guard var current = session else { return }
        do {
            let result = try current.submit(answer, at: now, using: &random)
            session = current
            switch result {
            case .advanced:
                answer = ""
                speakNewQuestion()
            case .expired:
                finishAudioAndTimer()
            default: break
            }
        } catch { configurationError = "The practice settings are invalid. End this session and check the ranges." }
    }
    func pause() {
        guard var current = session, current.phase == .running else { return }
        current.pause(at: now)
        session = current
        remainingSeconds = current.displayedSeconds(at: now)
        timer?.invalidate()
        timer = nil
        speech.stop()
    }
    func resume() {
        guard var current = session, current.phase == .paused else { return }
        current.resume(at: now)
        session = current
        startTimer()
        speakNewQuestion()
    }
    func end() {
        guard var current = session else { return }
        current.finish()
        session = current
        finishAudioAndTimer()
    }
    func returnToSetup() {
        finishAudioAndTimer()
        session = nil
        answer = ""
    }
    func repeatQuestion() {
        guard phase == .running, let question = session?.question else { return }
        speechError = nil
        speech.speak(question.spokenText, preferences: preferences)
    }
    func automaticSpeechChanged() {
        if preferences.automaticSpeech { speakNewQuestion() } else { speech.stop() }
    }
    func testVoice() {
        speechError = nil
        speech.speak("Eight plus six", preferences: preferences)
    }
    private func speakNewQuestion() {
        guard preferences.automaticSpeech, phase == .running, let question = session?.question else { return }
        speech.speak(question.spokenText, preferences: preferences)
    }
    private func startTimer() {
        timer?.invalidate()
        let next = Timer(timeInterval: 0.10, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
        timer = next
        RunLoop.main.add(next, forMode: .common)
    }
    private func tick() {
        guard var current = session, current.phase == .running else { return }
        let seconds = current.displayedSeconds(at: now)
        if remainingSeconds != seconds { remainingSeconds = seconds }
        if current.update(at: now) { session = current; finishAudioAndTimer() }
    }
    private func finishAudioAndTimer() {
        timer?.invalidate()
        timer = nil
        speech.stop()
        remainingSeconds = 0
    }
}
