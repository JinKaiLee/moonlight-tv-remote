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
    @AppStorage("zetamac.feedback.v1") private var archivedFeedback = Data()
    @AppStorage("zetamac.input.v1") private var archivedInput = Data()
    @Published var inputPreferences = AnswerInputPreferences() {
        didSet { if let data = try? JSONEncoder().encode(inputPreferences) { archivedInput = data } }
    }
    @Published var feedbackPreferences = FeedbackPreferences() {
        didSet { if let data = try? JSONEncoder().encode(feedbackPreferences) { archivedFeedback = data } }
    }
    @Published private(set) var archive = GameArchive()
    @Published private(set) var storageError: String?
    @Published private(set) var previousBest: Int?
    @Published private(set) var newRecord = false
    @Published private(set) var recordCelebrationCount = 0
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
    private let feedback: FeedbackPlayer
    private let historyStore: GameHistoryStore
    private var historyCanBeSaved = true
    private var random = SystemRandomNumberGenerator()
    private var timer: Timer?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        let testing = arguments.contains("-ui-testing")
        isUITesting = testing
        speech = SpeechPlayer(silentTestMode: testing)
        feedback = FeedbackPlayer(silent: testing)
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ZetamacVoice", isDirectory: true)
        historyStore = GameHistoryStore(url: directory.appendingPathComponent(testing ? "TestHistory.json" : "History.json"))
        voices = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted { ($0.language, $0.name, $0.identifier) < ($1.language, $1.name, $1.identifier) }
            .map { InstalledVoice(id: $0.identifier, name: $0.name, language: $0.language) }
        if testing && arguments.contains("-reset-history") { try? FileManager.default.removeItem(at: historyStore.url) }
        do { archive = try historyStore.load() }
        catch { historyCanBeSaved = false; storageError = "Saved history couldn't be read. Your existing file has been kept safe." }
        if arguments.contains("-reset-preferences") { archivedPreferences = Data(); archivedFeedback = Data(); archivedInput = Data() }
        if let saved = try? JSONDecoder().decode(PracticePreferences.self, from: archivedPreferences) {
            preferences = saved
        }
        if let saved = try? JSONDecoder().decode(FeedbackPreferences.self, from: archivedFeedback) { feedbackPreferences = saved }
        if let saved = try? JSONDecoder().decode(AnswerInputPreferences.self, from: archivedInput) { inputPreferences = saved }
        if testing && arguments.contains("-system-keypad") { inputPreferences.style = .system }
        if isUITesting && arguments.contains("-single-question") {
            var test = PracticePreferences()
            test.rules = [.init(operation: .addition, firstMinimum: 1, firstMaximum: 1, secondMinimum: 1, secondMaximum: 1)]
            if let position = arguments.firstIndex(of: "-test-duration"), arguments.indices.contains(position + 1),
               let duration = Int(arguments[position + 1]) { test.durationSeconds = duration }
            preferences = test
        }
        if testing && arguments.contains("-two-digit-question") {
            preferences.rules = [.init(operation: .addition, firstMinimum: 6, firstMaximum: 6, secondMinimum: 6, secondMaximum: 6)]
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
    var currentBest: Int? { archive.best(for: preferences) }
    var currentRecord: GameRecord? { guard let id = session?.id else { return nil }; return archive.games.first { $0.id == id } }
    func navigationFeedback() { feedback.play(.navigation, preferences: feedbackPreferences) }
    func previewCelebration() { feedback.play(.record, preferences: feedbackPreferences) }
    func pressDigit(_ digit: Int) {
        guard phase == .running, (0...9).contains(digit) else { return }
        feedback.keyTap(preferences: feedbackPreferences)
        updateAnswer(answer + String(digit))
    }
    func eraseDigit() {
        guard phase == .running else { return }
        feedback.keyTap(preferences: feedbackPreferences)
        updateAnswer(String(answer.dropLast()))
    }
    func clearAnswer() { updateAnswer("") }
    func practiceAgain(_ game: GameRecord) {
        preferences.durationSeconds = game.preferences.durationSeconds
        preferences.rules = game.preferences.rules
        start()
    }

    func start() {
        do {
            var next = try PracticeSession(preferences: preferences)
            try next.start(at: now, using: &random)
            speech.stop()
            answer = ""
            speechError = nil
            configurationError = nil
            session = next
            previousBest = archive.best(for: next.preferences)
            newRecord = false
            remainingSeconds = preferences.durationSeconds
            navigationFeedback()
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
                if let previousBest, current.score > previousBest, !newRecord {
                    newRecord = true
                    recordCelebrationCount += 1
                    feedback.play(.record, preferences: feedbackPreferences)
                }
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
        if current.phase == .finished { finishAudioAndTimer(); return }
        remainingSeconds = current.displayedSeconds(at: now)
        timer?.invalidate()
        timer = nil
        speech.stop()
        navigationFeedback()
    }
    func resume() {
        guard var current = session, current.phase == .paused else { return }
        current.resume(at: now)
        session = current
        startTimer()
        navigationFeedback()
        speakNewQuestion()
    }
    func end() {
        guard var current = session else { return }
        current.finish(at: now)
        session = current
        finishAudioAndTimer()
        feedback.play(.finish, preferences: feedbackPreferences)
    }
    func returnToSetup() {
        finishAudioAndTimer()
        session = nil
        answer = ""
        navigationFeedback()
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
        guard let current = session, current.phase == .finished,
              !archive.games.contains(where: { $0.id == current.id }) else { return }
        archive.insert(GameRecord(session: current))
        guard historyCanBeSaved else { return }
        do { try historyStore.save(archive); storageError = nil }
        catch { storageError = "This game's history couldn't be saved to storage. Keep the app open and try another session." }
    }
}
