import AVFoundation
import Combine
import Foundation
import SwiftUI

@MainActor
final class PracticeModel: ObservableObject {
    private static let voiceSample = "Two plus nine"
    @AppStorage("zetamac.preferences.v1") private var archivedPreferences = Data()
    @AppStorage("zetamac.feedback.v1") private var archivedFeedback = Data()
    @AppStorage("zetamac.answer-streak.v1") private var archivedAnswerStreak = Data()
    @AppStorage("zetamac.streak-mode") private var archivedStreakMode = StreakMode.both
    @AppStorage("zetamac.adaptive.question-order") private var archivedAdaptiveOrder = AdaptiveQuestionOrder.shuffled
    @AppStorage("zetamac.input.v1") private var archivedInput = Data()
    @AppStorage("zetamac.focus-facts.v1") private var archivedFocusFacts = Data()
    @AppStorage("zetamac.theme.v1") private var archivedTheme = Data()
    @AppStorage("zetamac.question-flow.v1") private var archivedQuestionFlow = Data()
    @AppStorage("zetamac.natural-voice.v1") private var archivedNaturalVoice = NaturalVoice.voiceOne.rawValue
    @AppStorage("zetamac.practice-openai-voice.v1") private var archivedOpenAIVoice = ""
    @AppStorage("zetamac.practice-openai-vibe.v1") private var archivedOpenAIVibe = ""
    @Published var themePreferences = ThemePreferences() {
        didSet { if let data = try? JSONEncoder().encode(themePreferences) { archivedTheme = data } }
    }
    @Published var questionFlow = QuestionFlowPreferences() {
        didSet { if let data = try? JSONEncoder().encode(questionFlow) { archivedQuestionFlow = data } }
    }
    @Published var inputPreferences = AnswerInputPreferences() {
        didSet { if let data = try? JSONEncoder().encode(inputPreferences) { archivedInput = data } }
    }
    @Published private(set) var focusFacts: [FocusFact] = [] {
        didSet { if let data = try? JSONEncoder().encode(focusFacts) { archivedFocusFacts = data } }
    }
    @Published var feedbackPreferences = FeedbackPreferences() {
        didSet { if let data = try? JSONEncoder().encode(feedbackPreferences) { archivedFeedback = data } }
    }
    @Published private(set) var answerStreak = AnswerStreak()
    @Published var streakMode = StreakMode.both {
        didSet {
            archivedStreakMode = streakMode
            guard var current = session, current.phase == .paused || current.phase == .running else { return }
            current.setStreakTracking(streakMode.includes(adaptive: current.adaptiveGoalSeconds != nil))
            session = current
        }
    }
    @Published var adaptiveQuestionOrder = AdaptiveQuestionOrder.shuffled {
        didSet { archivedAdaptiveOrder = adaptiveQuestionOrder }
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
    @Published private(set) var naturalPlaybackCount = 0
    @Published private(set) var naturalPlaybackRate: Float = 1
    @Published private(set) var openAIPlaybackCount = 0
    @Published var speechError: String?
    @Published var configurationError: String?
    @Published private(set) var voices: [InstalledVoice] = []
    @Published private(set) var naturalVoice: NaturalVoice? = .voiceOne
    @Published private(set) var openAIVoice: String?
    @Published var openAIPracticeVibe = "" {
        didSet { archivedOpenAIVibe = openAIPracticeVibe }
    }
    let isUITesting: Bool
    private let speech: SpeechPlayer
    private let feedback: FeedbackPlayer
    private let historyStore: GameHistoryStore
    private var historyCanBeSaved = true
    private var random = SystemRandomNumberGenerator()
    private var timer: Timer?
    private var streakSaveTask: Task<Void, Never>?
    private var questionSpeechTask: Task<Void, Never>?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        let testing = arguments.contains("-ui-testing")
        isUITesting = testing
        speech = SpeechPlayer(silentTestMode: testing && !arguments.contains("-test-natural-voice") && !OpenAISpeechConnection.usesFixture)
        feedback = FeedbackPlayer(silent: testing && !arguments.contains("-test-answer-effects"))
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ZetamacVoice", isDirectory: true)
        historyStore = GameHistoryStore(url: directory.appendingPathComponent(testing ? "TestHistory.json" : "History.json"))
        refreshVoices()
        if testing && arguments.contains("-reset-history") { try? FileManager.default.removeItem(at: historyStore.url) }
        do { archive = try historyStore.load() }
        catch { historyCanBeSaved = false; storageError = "Saved history couldn't be read. Your existing file has been kept safe." }
        if arguments.contains("-reset-preferences") {
            archivedPreferences = Data()
            archivedFeedback = Data()
            archivedAnswerStreak = Data()
            archivedStreakMode = .both
            archivedAdaptiveOrder = .shuffled
            archivedInput = Data()
            archivedFocusFacts = Data()
            UserDefaults.standard.removeObject(forKey: "zetamac.adaptive.selected-only")
            UserDefaults.standard.removeObject(forKey: "zetamac.adaptive.ranking")
            UserDefaults.standard.removeObject(forKey: "zetamac.adaptive.duration")
            UserDefaults.standard.removeObject(forKey: "zetamac.duration.control")
            archivedTheme = Data()
            archivedQuestionFlow = Data()
            archivedNaturalVoice = NaturalVoice.voiceOne.rawValue
            archivedOpenAIVoice = ""
            archivedOpenAIVibe = ""
        }
        if let saved = try? JSONDecoder().decode(PracticePreferences.self, from: archivedPreferences) {
            preferences = saved
        }
        if let saved = try? JSONDecoder().decode(FeedbackPreferences.self, from: archivedFeedback) { feedbackPreferences = saved }
        if let saved = try? JSONDecoder().decode(AnswerStreak.self, from: archivedAnswerStreak) { answerStreak = saved }
        streakMode = archivedStreakMode
        adaptiveQuestionOrder = archivedAdaptiveOrder
        if let saved = try? JSONDecoder().decode(AnswerInputPreferences.self, from: archivedInput) { inputPreferences = saved }
        if let saved = try? JSONDecoder().decode([FocusFact].self, from: archivedFocusFacts) { focusFacts = saved }
        if let saved = try? JSONDecoder().decode(ThemePreferences.self, from: archivedTheme) { themePreferences = saved }
        if let saved = try? JSONDecoder().decode(QuestionFlowPreferences.self, from: archivedQuestionFlow) { questionFlow = saved }
        naturalVoice = NaturalVoice(rawValue: archivedNaturalVoice)
        if OpenAICatalog.bundled?.voices.contains(archivedOpenAIVoice) == true {
            openAIVoice = archivedOpenAIVoice
        }
        if OpenAICatalog.bundled?.vibes.contains(where: { $0.id == archivedOpenAIVibe }) == true {
            openAIPracticeVibe = archivedOpenAIVibe
        }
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
        speech.onNaturalPlayback = { [weak self] rate in
            self?.naturalPlaybackRate = rate
            self?.naturalPlaybackCount += 1
        }
        speech.onOpenAIPlayback = { [weak self] in
            self?.openAIPlaybackCount += 1
            self?.speechError = nil
        }
        speech.onError = { [weak self] message in self?.speechError = message }
        speech.onInterruption = { [weak self] in self?.pause() }
        if let naturalVoice, openAIVoice == nil { speech.prepareNaturalVoice(naturalVoice) }
    }
    deinit {
        timer?.invalidate()
        streakSaveTask?.cancel()
        questionSpeechTask?.cancel()
    }

    var automaticVoice: InstalledVoice? {
        InstalledVoice.automaticChoice(in: voices, preferredLanguage: speechLanguage)
    }
    var selectedVoice: InstalledVoice? {
        voices.first { $0.id == preferences.voiceIdentifier }
    }
    var selectedVoiceName: String {
        if let openAIVoice { return "\(openAIVoice.capitalized) (OpenAI)" }
        return naturalVoice?.title ?? selectedVoice?.name ?? "Apple Automatic"
    }

    func selectOpenAIVoice(_ voice: String) {
        stopVoicePreview()
        speechError = nil
        openAIVoice = voice
        archivedOpenAIVoice = voice
    }

    func clearOpenAIVoice() {
        stopVoicePreview()
        openAIVoice = nil
        archivedOpenAIVoice = ""
        speechError = nil
        if let naturalVoice { speech.prepareNaturalVoice(naturalVoice) }
    }

    func selectNaturalVoice(_ voice: NaturalVoice) {
        stopVoicePreview()
        openAIVoice = nil
        archivedOpenAIVoice = ""
        speechError = nil
        naturalVoice = voice
        archivedNaturalVoice = voice.rawValue
        speech.prepareNaturalVoice(voice)
    }

    func selectAppleVoice(_ identifier: String) {
        stopVoicePreview()
        openAIVoice = nil
        archivedOpenAIVoice = ""
        speechError = nil
        naturalVoice = nil
        archivedNaturalVoice = -1
        preferences.voiceIdentifier = identifier
    }
    private var speechLanguage: String {
        Locale.preferredLanguages.first { $0 == "en" || $0.hasPrefix("en-") } ?? "en-US"
    }
    func refreshVoices() {
        let updated = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "en" || $0.language.hasPrefix("en-") }
            .sorted { ($0.name, $0.language, $0.identifier) < ($1.name, $1.language, $1.identifier) }
            .map { voice in
                let quality: InstalledVoice.Quality
                switch voice.quality {
                case .premium: quality = .premium
                case .enhanced: quality = .enhanced
                default: quality = .standard
                }
                return InstalledVoice(id: voice.identifier, name: voice.name, language: voice.language,
                                      quality: quality, isNovelty: voice.voiceTraits.contains(.isNoveltyVoice))
            }
        if updated != voices { voices = updated }
    }
    var phase: SessionPhase { session?.phase ?? .ready }
    var score: Int { session?.score ?? 0 }
    var countdown: String { practiceTimerText(remainingSeconds) }
    var currentBest: Int? { archive.best(for: preferences) }
    var currentRecord: GameRecord? { guard let id = session?.id else { return nil }; return archive.games.first { $0.id == id } }
    func navigationFeedback() { feedback.play(.navigation, preferences: feedbackPreferences) }
    func previewCelebration() { feedback.play(.record, preferences: feedbackPreferences) }
    func previewAnswerSound(correct: Bool) {
        feedback.playAnswer(correct: correct, preferences: feedbackPreferences, preview: true)
    }
    func pressDigit(_ digit: Int) {
        guard phase == .running, (0...9).contains(digit) else { return }
        updateAnswer(answer + String(digit))
        queueKeyHaptic()
    }
    func eraseDigit() {
        guard phase == .running else { return }
        updateAnswer(String(answer.dropLast()))
        queueKeyHaptic()
    }
    func clearAnswer() { updateAnswer("") }
    var includedFocusFacts: [FocusFact] { focusFacts.filter(\.isIncluded) }

    func focusFact(for question: ArithmeticQuestion) -> FocusFact? {
        focusFacts.first { $0.question == question }
    }
    func setFocus(_ question: ArithmeticQuestion, frequency: ReviewFrequency?) {
        if let index = focusFacts.firstIndex(where: { $0.question == question }) {
            if let frequency {
                var fact = focusFacts[index]
                fact.frequency = frequency
                fact.customTurns = nil
                focusFacts[index] = fact
            } else { focusFacts.remove(at: index) }
        } else if let frequency {
            focusFacts.append(FocusFact(question: question, frequency: frequency))
        }
    }
    func toggleFocus(_ question: ArithmeticQuestion) {
        setFocus(question, frequency: focusFact(for: question) == nil ? .regular : nil)
    }
    func setFocusTurns(_ turns: Int, for question: ArithmeticQuestion) {
        guard let index = focusFacts.firstIndex(where: { $0.question == question }) else { return }
        focusFacts[index].customTurns = min(20, max(1, turns))
    }
    func setFocusIncluded(_ included: Bool, for question: ArithmeticQuestion) {
        guard let index = focusFacts.firstIndex(where: { $0.question == question }) else { return }
        focusFacts[index].excludedFromSelectedDrill = included ? nil : true
    }
    func setAllFocusIncluded(_ included: Bool) {
        focusFacts = focusFacts.map { fact in
            var updated = fact
            updated.excludedFromSelectedDrill = included ? nil : true
            return updated
        }
    }
    func practiceAgain(_ game: GameRecord) {
        if let goal = game.adaptiveGoalSeconds {
            var plan = game.adaptivePlan ?? AdaptiveTrainingPlan()
            plan.questionOrder = plan.questionOrder ?? adaptiveQuestionOrder
            startSession(game.preferences, goal: goal, plan: plan)
            return
        }
        preferences.durationSeconds = game.preferences.durationSeconds
        preferences.rules = game.preferences.rules
        start()
    }

    func start() {
        startSession(preferences)
    }
    func startAdaptive(operation: MathOperation, duration: Int, goal: Double, ranking: AdaptiveRanking,
                       only selection: [FocusFact]? = nil) {
        var selected = preferences
        if let selection {
            let operations = Set(selection.map { $0.question.operation })
            selected.rules = PracticePreferences().rules.filter { operations.contains($0.operation) }
        } else {
            guard var rule = selected.rules.first(where: { $0.operation == operation }) else { return }
            rule.enabled = true
            selected.rules = [rule]
        }
        selected.durationSeconds = duration
        var plan = AdaptiveTrainingPlan()
        plan.ranking = ranking
        plan.questionOrder = adaptiveQuestionOrder
        plan.selectedOnly = selection != nil
        plan.facts = selection ?? includedFocusFacts
        startSession(selected, goal: goal, plan: plan)
    }
    private func startSession(_ settings: PracticePreferences, goal: Double? = nil, plan: AdaptiveTrainingPlan? = nil) {
        do {
            let review = goal.flatMap { target in
                settings.rules.first(where: \.enabled).map { rule in
                    GameArchive.rankedFacts(in: archive.recentGames(for: rule.operation), operation: rule.operation,
                                            goal: target, ranking: plan?.ranking ?? .mostMissed)
                }
            } ?? []
            var next = try PracticeSession(preferences: settings, adaptiveGoalSeconds: goal, reviewFacts: review,
                                           adaptivePlan: plan, tracksStreak: streakMode.includes(adaptive: goal != nil))
            try next.start(at: now, using: &random)
            _ = try next.prepareNextQuestion(using: &random)
            speech.stop()
            answer = ""
            speechError = nil
            configurationError = nil
            session = next
            previousBest = goal == nil ? archive.best(for: settings) : nil
            newRecord = false
            remainingSeconds = settings.durationSeconds
            feedback.beginRound(preferences: feedbackPreferences)
            navigationFeedback()
            startTimer()
            speakNewQuestion()
        } catch { configurationError = settings.validationMessages.first ?? "Check your practice settings." }
    }
    func skipAdaptiveQuestion() {
        guard var current = session else { return }
        do {
            let result = try current.skip(at: now, using: &random)
            if result == .advanced { _ = try current.prepareNextQuestion(using: &random) }
            session = current
            if result == .advanced {
                answer = ""
                breakAnswerStreak()
                queueQuestionSpeech()
            } else if result == .expired { finishAudioAndTimer() }
        } catch { configurationError = "The practice settings are invalid. End this session and check the ranges." }
    }
    func updateAnswer(_ input: String) {
        guard phase == .running else { return }
        let nextAnswer = input.utf8.count <= 12 && input.utf8.allSatisfy({ (48...57).contains($0) })
            ? input : String(input.lazy.compactMap { character -> Character? in
            guard let digit = character.wholeNumberValue, (0...9).contains(digit) else { return nil }
            return Character(String(digit))
        }.prefix(12))
        guard nextAnswer != answer, var current = session else { return }
        let countsAsAttempt = !answer.hasPrefix(nextAnswer)
        do {
            let result = try current.submit(nextAnswer, at: now, countsAsAttempt: countsAsAttempt, using: &random)
            switch result {
            case .advanced:
                _ = try current.prepareNextQuestion(using: &random)
                session = current
                answer = ""
                if current.tracksStreak, current.answeredQuestions.last?.firstTryCorrect == true {
                    answerStreak.recordCorrect()
                    scheduleStreakSave()
                }
                let celebrate = !newRecord && previousBest.map { current.score > $0 } == true
                if celebrate {
                    newRecord = true
                    recordCelebrationCount += 1
                }
                queueAnswerFeedback(correct: true, celebrate: celebrate)
                queueQuestionSpeech()
            case .wrong:
                session = current
                answer = nextAnswer
                breakAnswerStreak()
                queueAnswerFeedback(correct: false)
            case .incorrect:
                answer = nextAnswer
            case .expired:
                session = current
                finishAudioAndTimer()
            case .ignored: break
            }
        } catch { configurationError = "The practice settings are invalid. End this session and check the ranges." }
    }
    private func queueKeyHaptic() {
        guard feedbackPreferences.haptics else { return }
        Task { [weak self] in
            guard let self, phase == .running else { return }
            feedback.keyTap(preferences: feedbackPreferences)
        }
    }
    private func queueAnswerFeedback(correct: Bool, celebrate: Bool = false) {
        let sessionID = session?.id
        Task { [weak self] in
            guard let self, phase == .running, session?.id == sessionID else { return }
            feedback.playAnswer(correct: correct, preferences: feedbackPreferences)
            if celebrate { feedback.play(.record, preferences: feedbackPreferences) }
        }
    }
    private func queueQuestionSpeech() {
        questionSpeechTask?.cancel()
        questionSpeechTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            self?.speakNewQuestion()
        }
    }
    private func breakAnswerStreak() {
        guard session?.tracksStreak == true, answerStreak.current > 0 else { return }
        answerStreak.breakStreak()
        scheduleStreakSave()
    }
    private func scheduleStreakSave() {
        guard streakSaveTask == nil else { return }
        streakSaveTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            self?.persistStreak()
        }
    }
    private func persistStreak() {
        guard let pending = streakSaveTask else { return }
        streakSaveTask = nil
        pending.cancel()
        if let data = try? JSONEncoder().encode(answerStreak) { archivedAnswerStreak = data }
    }
    func pause() {
        guard var current = session, current.phase == .running else { return }
        current.pause(at: now)
        session = current
        if current.phase == .finished { finishAudioAndTimer(); return }
        remainingSeconds = current.displayedSeconds(at: now)
        timer?.invalidate()
        timer = nil
        questionSpeechTask?.cancel()
        feedback.endRound()
        persistStreak()
        speech.stop()
        navigationFeedback()
    }
    func resume() {
        guard var current = session, current.phase == .paused else { return }
        current.resume(at: now)
        session = current
        startTimer()
        feedback.beginRound(preferences: feedbackPreferences)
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
        guard phase == .running else { return }
        questionSpeechTask?.cancel()
        speechError = nil
        speakCurrentQuestion()
    }
    func automaticSpeechChanged() {
        questionSpeechTask?.cancel()
        if preferences.automaticSpeech { speakNewQuestion() } else { speech.stop() }
    }
    func testVoice(identifier: String? = nil) {
        speechError = nil
        if identifier == nil, let openAIVoice { previewOpenAIVoice(openAIVoice) }
        else if identifier == nil, let naturalVoice { previewNaturalVoice(naturalVoice) }
        else { speakApple(Self.voiceSample, identifier: identifier ?? preferences.voiceIdentifier) }
    }
    func previewOpenAIVoice(_ voice: String) {
        speechError = nil
        stopVoicePreview()
        guard let connection = OpenAISpeechConnection.load() else {
            speechError = "Set up Speech Server to hear this OpenAI voice."
            return
        }
        speech.speakOpenAI(openAIRequest(Self.voiceSample, voice: voice), upcoming: nil, connection: connection,
                           fallback: nil, preferences: preferences, preview: true)
    }
    func previewNaturalVoice(_ voice: NaturalVoice) {
        speechError = nil
        let sample = voice == .marinCalm ? "2 plus 9" : Self.voiceSample
        speech.speak(sample, voice: nil, preferences: preferences, natural: voice)
    }
    func stopVoicePreview() {
        if phase != .running { speech.stop() }
    }
    private func speakNewQuestion() {
        guard preferences.automaticSpeech, phase == .running else { return }
        speakCurrentQuestion()
    }
    private func speakCurrentQuestion() {
        guard let current = session, let question = current.question else { return }
        if let openAIVoice {
            guard let connection = OpenAISpeechConnection.load() else {
                speechError = "Set up Speech Server in Voice settings. Using an Apple voice."
                speakApple(question.spokenText, identifier: preferences.voiceIdentifier)
                return
            }
            let upcoming = preferences.automaticSpeech ? current.preparedQuestion : nil
            speech.speakOpenAI(openAIRequest(question.spokenText, voice: openAIVoice),
                               upcoming: upcoming.map { openAIRequest($0.spokenText, voice: openAIVoice) },
                               connection: connection, fallback: appleVoice(preferences.voiceIdentifier),
                               preferences: preferences, preview: false)
            return
        }
        guard let naturalVoice else {
            speakApple(question.spokenText, identifier: preferences.voiceIdentifier)
            return
        }
        speech.speak(question.spokenText, voice: nil, preferences: preferences,
                     natural: naturalVoice, upcoming: current.preparedQuestion?.spokenText)
    }
    private func speakApple(_ text: String, identifier: String) {
        speech.speak(text, voice: appleVoice(identifier), preferences: preferences)
    }
    private func appleVoice(_ identifier: String) -> AVSpeechSynthesisVoice? {
        let voice = identifier.isEmpty ? nil : AVSpeechSynthesisVoice(identifier: identifier)
        return voice ?? automaticVoice.flatMap { AVSpeechSynthesisVoice(identifier: $0.id) }
            ?? AVSpeechSynthesisVoice(language: speechLanguage)
    }
    private func openAIRequest(_ text: String, voice: String) -> OpenAISpeechRequest {
        OpenAISpeechRequest(input: text, voice: voice, vibe: openAIPracticeVibe, practice: true)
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
        questionSpeechTask?.cancel()
        feedback.endRound()
        persistStreak()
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
