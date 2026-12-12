import Foundation

struct InstalledVoice: Identifiable, Equatable {
    enum Quality: Int, CaseIterable {
        case standard, enhanced, premium

        var title: String {
            switch self {
            case .standard: return "Standard"
            case .enhanced: return "Enhanced"
            case .premium: return "Premium"
            }
        }
    }

    let id: String
    let name: String
    let language: String
    let quality: Quality
    let isNovelty: Bool

    static func automaticChoice(in voices: [Self], preferredLanguage: String) -> Self? {
        let preferred = preferredLanguage.lowercased()
        return voices.filter { !$0.isNovelty && $0.quality != .standard }.min { first, second in
            if first.quality != second.quality { return first.quality.rawValue > second.quality.rawValue }
            let firstMatches = first.language.lowercased() == preferred
            let secondMatches = second.language.lowercased() == preferred
            if firstMatches != secondMatches { return firstMatches }
            return (first.name, first.id) < (second.name, second.id)
        }
    }
}

public enum AnswerKeypadStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case raised, rectangular, system
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .raised: return "Raised circles"
        case .rectangular: return "iOS-style"
        case .system: return "System"
        }
    }
}

public struct KeypadDimensions: Codable, Equatable, Sendable {
    public var keyWidth: Int?
    public var keyHeight: Int?
    public var columnGap: Int?
    public var rowGap: Int?
    public var bottomGap: Int?
    public init() {}
}

public struct AnswerInputPreferences: Codable, Equatable, Sendable {
    public var style = AnswerKeypadStyle.raised
    public var elevation = 0.95
    public var circles: KeypadDimensions?
    public var rectangles: KeypadDimensions?
    public init() {}

    public subscript(style: AnswerKeypadStyle) -> KeypadDimensions {
        get { (style == .rectangular ? rectangles : circles) ?? KeypadDimensions() }
        set {
            if style == .rectangular { rectangles = newValue }
            else { circles = newValue }
        }
    }
}

// Protect the question and bottom controls while positioning the keys higher.
public struct KeypadPlacement: Equatable, Sendable {
    public let diameter: Double
    public let keyHeight: Double
    public let columnGap: Double
    public let rowGap: Double
    public let bottomGap: Double
    public var width: Double { diameter * 3 + columnGap * 2 }
    public var height: Double { keyHeight * 4 + rowGap * 3 }
    public init(width: Double, height: Double, elevation: Double, spaceAbove: Double = 180,
                style: AnswerKeypadStyle = .raised, dimensions: KeypadDimensions = KeypadDimensions()) {
        if style == .rectangular || dimensions != KeypadDimensions() {
            let rectangle = style == .rectangular
            let contentWidth = max(0, width - 48)
            let contentHeight = max(0, height - spaceAbove - 64)
            let defaultCircle = min(76, max(44, (width - 100) / 3), max(44, (height - 320) / 4))
            let defaultColumn = rectangle ? 6 : min(26, max(12, (width - 32 - defaultCircle * 3) / 2))
            let defaultRow: Double = rectangle ? 6 : (defaultCircle >= 68 ? 20 : 10)
            columnGap = min(max(0, Double(dimensions.columnGap ?? Int(defaultColumn))), max(0, (contentWidth - 108) / 2))
            rowGap = min(max(0, Double(dimensions.rowGap ?? Int(defaultRow))), max(0, (contentHeight - 144) / 3))
            let maxWidth = max(0, (contentWidth - 2 * columnGap) / 3)
            let maxHeight = max(0, (contentHeight - 3 * rowGap) / 4)
            let desiredWidth = dimensions.keyWidth.map(Double.init) ?? (rectangle ? maxWidth : defaultCircle)
            diameter = min(max(1, desiredWidth), maxWidth, rectangle ? maxWidth : maxHeight)
            keyHeight = rectangle ? min(max(1, Double(dimensions.keyHeight ?? 52)), maxHeight) : diameter
            let highest = max(0, height - spaceAbove - (keyHeight * 4 + rowGap * 3))
            let lowest = min(rectangle ? 72 : 80, highest)
            let amount = elevation.isFinite ? min(1, max(0, elevation)) : 0.95
            let automaticBottom = rectangle ? lowest : lowest + (highest - lowest) * amount
            bottomGap = min(highest, max(64, dimensions.bottomGap.map(Double.init) ?? automaticBottom))
            return
        }
        diameter = min(76, max(44, (width - 100) / 3), max(44, (height - 320) / 4))
        keyHeight = diameter
        columnGap = min(26, max(12, (width - 32 - diameter * 3) / 2))
        rowGap = diameter >= 68 ? 20 : 10
        let keypadHeight = diameter * 4 + rowGap * 3
        let highest = max(0, height - spaceAbove - keypadHeight)
        let lowest = min(80, highest)
        let amount = elevation.isFinite ? min(1, max(0, elevation)) : 0.95
        bottomGap = lowest + (highest - lowest) * amount
    }
}

public enum MathOperation: String, Codable, CaseIterable, Identifiable, Sendable {
    case addition, subtraction, multiplication, division
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .addition: return "Addition"
        case .subtraction: return "Subtraction"
        case .multiplication: return "Multiplication"
        case .division: return "Division"
        }
    }
    public var symbol: String {
        switch self {
        case .addition: return "+"
        case .subtraction: return "−"
        case .multiplication: return "×"
        case .division: return "÷"
        }
    }
    public var spokenOperator: String {
        switch self {
        case .addition: return "plus"
        case .subtraction: return "minus"
        case .multiplication: return "times"
        case .division: return "divided by"
        }
    }
}

public struct OperationRule: Codable, Equatable, Identifiable, Sendable {
    public let operation: MathOperation
    public var enabled: Bool
    public var firstMinimum: Int
    public var firstMaximum: Int
    public var secondMinimum: Int
    public var secondMaximum: Int
    public var id: String { operation.rawValue }

    public init(operation: MathOperation, enabled: Bool = true,
                firstMinimum: Int, firstMaximum: Int, secondMinimum: Int, secondMaximum: Int) {
        self.operation = operation
        self.enabled = enabled
        self.firstMinimum = firstMinimum
        self.firstMaximum = firstMaximum
        self.secondMinimum = secondMinimum
        self.secondMaximum = secondMaximum
    }
    public var firstLabel: String {
        switch operation {
        case .subtraction, .division: return "Answer range"
        default: return "First number"
        }
    }
    public var secondLabel: String {
        switch operation {
        case .subtraction: return "Number to subtract"
        case .division: return "Divisor"
        default: return "Second number"
        }
    }
    public var summary: String {
        "\(firstMinimum)–\(firstMaximum) · \(secondMinimum)–\(secondMaximum)"
    }
    public var validationMessage: String? {
        guard [firstMinimum, firstMaximum, secondMinimum, secondMaximum].allSatisfy({ (0...9_999).contains($0) }) else {
            return "Use whole numbers from 0 to 9,999."
        }
        guard firstMinimum <= firstMaximum, secondMinimum <= secondMaximum else {
            return "Each minimum must be no greater than its maximum."
        }
        if operation == .division && secondMinimum == 0 { return "The divisor must be at least 1." }
        return nil
    }
}

public enum AppAppearance: String, Codable, CaseIterable, Identifiable, Sendable {
    case system, light, dark
    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }
}

public struct PracticePreferences: Codable, Equatable, Sendable {
    public static let maximumDurationSeconds = Int(Int32.max)
    public var durationSeconds = 120
    public var automaticSpeech = true
    public var voiceIdentifier = ""
    public var speechRate = 0.48
    public var clipPlaybackRate: Float {
        let rate = min(0.65, max(0.20, speechRate))
        if rate < 0.48 {
            return Float(0.65 + 0.35 * (rate - 0.20) / 0.28)
        }
        return Float(1 + 0.65 * (rate - 0.48) / 0.17)
    }
    public var speechVolume = 1.0
    public var appearance = AppAppearance.system
    public var rules: [OperationRule] = [
        .init(operation: .addition, firstMinimum: 2, firstMaximum: 100, secondMinimum: 2, secondMaximum: 100),
        .init(operation: .subtraction, firstMinimum: 2, firstMaximum: 100, secondMinimum: 2, secondMaximum: 100),
        .init(operation: .multiplication, firstMinimum: 2, firstMaximum: 12, secondMinimum: 2, secondMaximum: 12),
        .init(operation: .division, firstMinimum: 2, firstMaximum: 12, secondMinimum: 2, secondMaximum: 12)
    ]
    public init() {}
    public var validationMessages: [String] {
        var messages: [String] = []
        if !(1...Self.maximumDurationSeconds).contains(durationSeconds) { messages.append("Enter a positive duration in seconds.") }
        if !rules.contains(where: \.enabled) { messages.append("Enable at least one operation.") }
        if Set(rules.map(\.operation)).count != rules.count { messages.append("An operation appears more than once.") }
        for rule in rules where rule.enabled {
            if let message = rule.validationMessage { messages.append("\(rule.operation.title): \(message)") }
        }
        return messages
    }
}

public struct ArithmeticQuestion: Codable, Hashable, Sendable {
    public let operation: MathOperation
    public let left: Int
    public let right: Int
    public let answer: Int
    public var displayText: String { "\(left) \(operation.symbol) \(right)" }
    public var spokenText: String { "\(left) \(operation.spokenOperator) \(right)" }

    public static func fact(_ operation: MathOperation, left: Int, right: Int) -> Self? {
        guard (0...99_980_001).contains(left), (0...9_999).contains(right) else { return nil }
        let answer: Int
        switch operation {
        case .addition:
            guard left <= 9_999 else { return nil }
            answer = left + right
        case .subtraction:
            guard left >= right, left - right <= 9_999 else { return nil }
            answer = left - right
        case .multiplication:
            guard left <= 9_999 else { return nil }
            answer = left * right
        case .division:
            guard right > 0, left.isMultiple(of: right), left / right <= 9_999 else { return nil }
            answer = left / right
        }
        return Self(operation: operation, left: left, right: right, answer: answer)
    }

    fileprivate func fits(_ rule: OperationRule) -> Bool {
        let first = operation == .subtraction || operation == .division ? answer : left
        return rule.enabled && rule.operation == operation && rule.validationMessage == nil
            && (rule.firstMinimum...rule.firstMaximum).contains(first)
            && (rule.secondMinimum...rule.secondMaximum).contains(right)
    }
}

public enum PracticeError: Error, Equatable { case invalidConfiguration }

public enum QuestionGenerator {
    public static func make<R: RandomNumberGenerator>(rules: [OperationRule], avoiding previous: ArithmeticQuestion? = nil,
                                                       using random: inout R) throws -> ArithmeticQuestion {
        let enabled = rules.filter(\.enabled)
        guard !enabled.isEmpty, enabled.allSatisfy({ $0.validationMessage == nil }) else {
            throw PracticeError.invalidConfiguration
        }
        var result: ArithmeticQuestion!
        for _ in 0..<12 {
            let rule = enabled[Int.random(in: enabled.indices, using: &random)]
            let first = Int.random(in: rule.firstMinimum...rule.firstMaximum, using: &random)
            let second = Int.random(in: rule.secondMinimum...rule.secondMaximum, using: &random)
            result = make(operation: rule.operation, first: first, second: second)
            if result != previous { break }
        }
        return result
    }

    fileprivate static func make(operation: MathOperation, first: Int, second: Int) -> ArithmeticQuestion {
        switch operation {
        case .addition: return .init(operation: .addition, left: first, right: second, answer: first + second)
        case .subtraction: return .init(operation: .subtraction, left: first + second, right: second, answer: first)
        case .multiplication: return .init(operation: .multiplication, left: first, right: second, answer: first * second)
        case .division: return .init(operation: .division, left: first * second, right: second, answer: first)
        }
    }

    fileprivate static func nextInOrder(rules: [OperationRule], position: inout Int) throws -> ArithmeticQuestion {
        let enabled = rules.filter(\.enabled)
        let remaining = enabled.map { rule in
            (rule.firstMaximum - rule.firstMinimum + 1) * (rule.secondMaximum - rule.secondMinimum + 1)
        }
        let total = remaining.reduce(0, +)
        guard total > 0 else { throw PracticeError.invalidConfiguration }
        var offset = position % total
        position = (offset + 1) % total
        for (rule, count) in zip(enabled, remaining) {
            if offset < count {
                let width = rule.secondMaximum - rule.secondMinimum + 1
                return make(operation: rule.operation, first: rule.firstMinimum + offset / width,
                            second: rule.secondMinimum + offset % width)
            }
            offset -= count
        }
        throw PracticeError.invalidConfiguration
    }
}

public enum SessionPhase: String, Equatable, Sendable { case ready, running, paused, finished }
public enum AnswerResult: Equatable { case advanced, wrong, incorrect, ignored, expired }

public enum StreakMode: String, CaseIterable, Sendable {
    case off, practice, adaptive, both

    public func includes(adaptive isAdaptive: Bool) -> Bool {
        switch self {
        case .off: return false
        case .practice: return !isAdaptive
        case .adaptive: return isAdaptive
        case .both: return true
        }
    }
}

public struct AnswerStreak: Codable, Equatable, Sendable {
    public private(set) var current = 0
    public private(set) var best = 0

    public init() {}

    public mutating func recordCorrect() {
        current += 1
        best = max(best, current)
    }

    public mutating func breakStreak() { current = 0 }
}

public struct PracticeSession: Sendable {
    public let id = UUID()
    public private(set) var phase = SessionPhase.ready
    public private(set) var score = 0
    public private(set) var question: ArithmeticQuestion?
    public let preferences: PracticePreferences
    public let adaptiveGoalSeconds: Double?
    public let adaptivePlan: AdaptiveTrainingPlan?
    public private(set) var answeredQuestions: [SolvedQuestion] = []
    public private(set) var unsolvedMisses: [ArithmeticQuestion] = []
    public private(set) var streak = AnswerStreak()
    public private(set) var tracksStreak: Bool
    public private(set) var trackedStreakThisRound: Bool
    public private(set) var questionIndex = 0
    private var missedCurrent = false
    private var nextOrderedPosition = 0
    private var review: AdaptiveReview?
    private var finishedElapsed: TimeInterval = 0
    private var lastAnswerElapsed: TimeInterval = 0
    private var deadline: TimeInterval?
    private var pausedRemaining: TimeInterval
    public private(set) var preparedQuestion: ArithmeticQuestion?

    public init(preferences: PracticePreferences, adaptiveGoalSeconds: Double? = nil,
                reviewFacts: [QuestionPerformance] = [], adaptivePlan: AdaptiveTrainingPlan? = nil,
                tracksStreak: Bool = true) throws {
        guard preferences.validationMessages.isEmpty,
              adaptiveGoalSeconds.map({ $0.isFinite && $0 > 0 }) ?? true else { throw PracticeError.invalidConfiguration }
        if adaptivePlan?.selectedOnly == true {
            guard adaptiveGoalSeconds != nil, adaptivePlan?.facts.contains(where: \.isIncluded) == true else {
                throw PracticeError.invalidConfiguration
            }
        }
        self.preferences = preferences
        self.adaptiveGoalSeconds = adaptiveGoalSeconds
        self.adaptivePlan = adaptivePlan
        self.tracksStreak = tracksStreak
        trackedStreakThisRound = tracksStreak
        pausedRemaining = TimeInterval(preferences.durationSeconds)
        if let goal = adaptiveGoalSeconds {
            review = AdaptiveReview(goal: goal, facts: reviewFacts, rules: preferences.rules,
                                    plan: adaptivePlan ?? AdaptiveTrainingPlan())
        }
    }
    public func remaining(at now: TimeInterval) -> TimeInterval {
        switch phase {
        case .running: return max(0, (deadline ?? now) - now)
        case .finished: return 0
        default: return pausedRemaining
        }
    }
    public func displayedSeconds(at now: TimeInterval) -> Int { Int(ceil(remaining(at: now))) }
    public func elapsed(at now: TimeInterval) -> TimeInterval {
        phase == .finished ? finishedElapsed : max(0, Double(preferences.durationSeconds) - remaining(at: now))
    }
    public mutating func start<R: RandomNumberGenerator>(at now: TimeInterval, using random: inout R) throws {
        questionIndex = 0
        nextOrderedPosition = 0
        missedCurrent = false
        unsolvedMisses = []
        streak = AnswerStreak()
        trackedStreakThisRound = tracksStreak
        question = try chooseQuestion(at: 0, avoiding: nil, using: &random)
        preparedQuestion = nil
        score = 0
        answeredQuestions = []
        finishedElapsed = 0
        lastAnswerElapsed = 0
        phase = .running
        pausedRemaining = TimeInterval(preferences.durationSeconds)
        deadline = now + pausedRemaining
    }
    @discardableResult public mutating func update(at now: TimeInterval) -> Bool {
        guard phase == .running, remaining(at: now) <= 0 else { return false }
        finish(at: now)
        return true
    }
    public mutating func pause(at now: TimeInterval) {
        guard phase == .running, !update(at: now) else { return }
        pausedRemaining = remaining(at: now)
        deadline = nil
        phase = .paused
    }
    public mutating func resume(at now: TimeInterval) {
        guard phase == .paused, pausedRemaining > 0 else { return }
        deadline = now + pausedRemaining
        phase = .running
    }
    public mutating func setStreakTracking(_ enabled: Bool) {
        tracksStreak = enabled
        trackedStreakThisRound = trackedStreakThisRound || enabled
    }
    public mutating func finish(at now: TimeInterval) {
        guard phase != .finished else { return }
        finishedElapsed = elapsed(at: now)
        let stalledAtTimeout = phase == .running && remaining(at: now) == 0
            && finishedElapsed - lastAnswerElapsed >= max(4, 2 * (adaptiveGoalSeconds ?? 1))
        if missedCurrent || stalledAtTimeout, let question { unsolvedMisses.append(question) }
        phase = .finished
        pausedRemaining = 0
        deadline = nil
    }
    public mutating func prepareNextQuestion<R: RandomNumberGenerator>(using random: inout R) throws -> ArithmeticQuestion? {
        guard phase == .running else { return nil }
        if preparedQuestion == nil {
            preparedQuestion = try chooseQuestion(at: questionIndex + 1, avoiding: question, using: &random)
        }
        return preparedQuestion
    }

    public mutating func submit<R: RandomNumberGenerator>(_ text: String, at now: TimeInterval, countsAsAttempt: Bool = true,
                                                         using random: inout R) throws -> AnswerResult {
        guard phase == .running else { return .ignored }
        guard !update(at: now) else { return .expired }
        guard let question, text.utf8.allSatisfy({ (48...57).contains($0) }),
              let value = Int(text) else { return .incorrect }
        guard value == question.answer else {
            // A partial entry such as “1” for 12 is part of typing the answer.
            guard countsAsAttempt, text.count >= String(question.answer).count else { return .incorrect }
            missedCurrent = true
            if tracksStreak { streak.breakStreak() }
            return .wrong
        }
        let elapsed = self.elapsed(at: now)
        let seconds = max(0, elapsed - lastAnswerElapsed)
        try advance(at: elapsed, using: &random)
        if tracksStreak, !missedCurrent { streak.recordCorrect() }
        answeredQuestions.append(SolvedQuestion(question: question, seconds: seconds, firstTryCorrect: !missedCurrent))
        review?.record(question, missed: missedCurrent, seconds: seconds, at: questionIndex - 1)
        missedCurrent = false
        score += 1
        return .advanced
    }

    public mutating func skip<R: RandomNumberGenerator>(at now: TimeInterval, using random: inout R) throws -> AnswerResult {
        guard phase == .running, adaptiveGoalSeconds != nil, let question else { return .ignored }
        guard !update(at: now) else { return .expired }
        try advance(at: elapsed(at: now), using: &random)
        unsolvedMisses.append(question)
        if tracksStreak { streak.breakStreak() }
        review?.record(question, missed: true, seconds: nil, at: questionIndex - 1)
        missedCurrent = false
        return .advanced
    }

    private mutating func advance<R: RandomNumberGenerator>(at elapsed: TimeInterval, using random: inout R) throws {
        question = try preparedQuestion ?? chooseQuestion(at: questionIndex + 1, avoiding: question, using: &random)
        questionIndex += 1
        lastAnswerElapsed = elapsed
        preparedQuestion = nil
    }

    private mutating func chooseQuestion<R: RandomNumberGenerator>(at index: Int, avoiding previous: ArithmeticQuestion?,
                                                                    using random: inout R) throws -> ArithmeticQuestion {
        if let repeated = review?.take(at: index, avoiding: previous, using: &random) { return repeated }
        if adaptivePlan?.questionOrder == .inOrder {
            let next = try QuestionGenerator.nextInOrder(rules: preferences.rules, position: &nextOrderedPosition)
            if next != previous { return next }
            return try QuestionGenerator.nextInOrder(rules: preferences.rules, position: &nextOrderedPosition)
        }
        return try QuestionGenerator.make(rules: preferences.rules, avoiding: previous, using: &random)
    }
}

public struct SolvedQuestion: Codable, Equatable, Sendable {
    public let question: ArithmeticQuestion
    public let seconds: TimeInterval
    public let firstTryCorrect: Bool?
    public init(question: ArithmeticQuestion, seconds: TimeInterval, firstTryCorrect: Bool? = nil) {
        self.question = question
        self.seconds = seconds
        self.firstTryCorrect = firstTryCorrect
    }
}

extension PracticePreferences {
    // Speech and appearance do not change the difficulty of a challenge.
    public var challengeKey: String {
        ([String(durationSeconds)] + rules.filter(\.enabled).sorted { $0.operation.rawValue < $1.operation.rawValue }.map {
            "\($0.operation.rawValue):\($0.firstMinimum):\($0.firstMaximum):\($0.secondMinimum):\($0.secondMaximum)"
        }).joined(separator: "|")
    }
    public var challengeTitle: String {
        let duration = durationSeconds % 60 == 0 ? "\(durationSeconds / 60) min" : "\(durationSeconds) sec"
        return duration + " · " + rules.filter(\.enabled).map { $0.operation.symbol }.joined(separator: " ")
    }
}

public struct GameRecord: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let date: Date
    public let preferences: PracticePreferences
    public let score: Int
    public let elapsedSeconds: TimeInterval
    public let completed: Bool
    public let questions: [SolvedQuestion]
    public let adaptiveGoalSeconds: Double?
    public let adaptivePlan: AdaptiveTrainingPlan?
    public let unsolvedMisses: [ArithmeticQuestion]?
    public let bestAnswerStreak: Int?
    public var isAdaptive: Bool { adaptiveGoalSeconds != nil }
    public var answersPerMinute: Double { elapsedSeconds > 0 ? Double(score) * 60 / elapsedSeconds : 0 }
    public var averageAnswerSeconds: Double? {
        questions.isEmpty ? nil : questions.reduce(0) { $0 + $1.seconds } / Double(questions.count)
    }
    public init(session: PracticeSession, date: Date = Date()) {
        id = session.id
        self.date = date
        preferences = session.preferences
        score = session.score
        elapsedSeconds = session.elapsed(at: 0)
        completed = elapsedSeconds >= Double(preferences.durationSeconds) - 0.01
        questions = session.answeredQuestions
        adaptiveGoalSeconds = session.adaptiveGoalSeconds
        adaptivePlan = session.adaptivePlan
        unsolvedMisses = session.unsolvedMisses.isEmpty ? nil : session.unsolvedMisses
        bestAnswerStreak = session.trackedStreakThisRound ? session.streak.best : nil
    }
}

public struct GameArchive: Codable, Equatable, Sendable {
    public var games: [GameRecord]
    public init(games: [GameRecord] = []) { self.games = games }
    public mutating func insert(_ game: GameRecord) {
        guard !games.contains(where: { $0.id == game.id }) else { return }
        games.append(game)
        games.sort { $0.date > $1.date }
    }
    public func best(for preferences: PracticePreferences) -> Int? {
        games.filter { !$0.isAdaptive && $0.preferences.challengeKey == preferences.challengeKey }.map(\.score).max()
    }
    public var totalAnswers: Int { games.reduce(0) { $0 + $1.score } }
    public var totalSeconds: Double { games.reduce(0) { $0 + $1.elapsedSeconds } }
}

public struct GameHistoryStore: Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }
    public func load() throws -> GameArchive {
        guard FileManager.default.fileExists(atPath: url.path) else { return GameArchive() }
        return try JSONDecoder().decode(GameArchive.self, from: Data(contentsOf: url))
    }
    public func save(_ archive: GameArchive) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(archive).write(to: url, options: .atomic)
    }
}

public struct QuestionPerformance: Identifiable, Equatable, Sendable {
    public let question: ArithmeticQuestion
    public fileprivate(set) var solved = 0
    public fileprivate(set) var misses = 0
    public fileprivate(set) var unsolved = 0
    public fileprivate(set) var slow = 0
    public fileprivate(set) var hesitations = 0
    public fileprivate(set) var tracked = 0
    fileprivate var totalSeconds: Double = 0
    public var id: ArithmeticQuestion { question }
    public var averageSeconds: Double? { solved > 0 ? totalSeconds / Double(solved) : nil }
    public var firstTryRate: Double? {
        tracked > 0 ? Double(tracked - misses) / Double(tracked) : nil
    }
}

public enum AdaptiveRanking: String, Codable, CaseIterable, Identifiable, Sendable {
    case mixed, stuck, slowest, mostMissed, oftenSlow, lowestAccuracy
    public var id: Self { self }
    public var title: String {
        switch self {
        case .mixed: return "Mixed difficulty"
        case .stuck: return "Most often stuck"
        case .slowest: return "Slowest answers"
        case .mostMissed: return "Most missed"
        case .oftenSlow: return "Most often over goal"
        case .lowestAccuracy: return "Lowest first-try accuracy"
        }
    }

    public var detail: String {
        switch self {
        case .mixed: return "Combines misses, unsolved attempts, and time over your goal."
        case .stuck: return "Prioritizes skips and unsolved attempts, then answers that took at least 4 seconds or twice the goal, whichever is longer."
        case .slowest: return "Ranks by average time to solve each question."
        case .mostMissed: return "Ranks by the number of attempts with a wrong answer or a skip."
        case .oftenSlow: return "Ranks by how often you solve each question above your time goal."
        case .lowestAccuracy: return "Ranks by first-try success rate on attempts with accuracy data."
        }
    }
}

public enum ReviewFrequency: Int, Codable, CaseIterable, Identifiable, Sendable {
    case least = 1, regular = 2, more = 3, most = 5
    public var id: Self { self }
    public var title: String {
        switch self {
        case .least: return "Least"
        case .regular: return "Normal"
        case .more: return "More"
        case .most: return "Most"
        }
    }
}

public struct FocusFact: Codable, Equatable, Identifiable, Sendable {
    public let question: ArithmeticQuestion
    public var frequency: ReviewFrequency
    public var customTurns: Int?
    public var excludedFromSelectedDrill: Bool?
    public var id: ArithmeticQuestion { question }
    public var turns: Int { customTurns.map { min(20, max(1, $0)) } ?? frequency.rawValue }
    public var isIncluded: Bool { excludedFromSelectedDrill != true }

    public init(question: ArithmeticQuestion, frequency: ReviewFrequency = .regular,
                customTurns: Int? = nil, excludedFromSelectedDrill: Bool? = nil) {
        self.question = question
        self.frequency = frequency
        self.customTurns = customTurns
        self.excludedFromSelectedDrill = excludedFromSelectedDrill
    }
}

public enum AdaptiveQuestionOrder: String, Codable, CaseIterable, Identifiable, Sendable {
    case shuffled, inOrder
    public var id: Self { self }
    public var title: String { self == .shuffled ? "Shuffle" : "In Order" }
}

public struct AdaptiveTrainingPlan: Codable, Equatable, Sendable {
    public var ranking = AdaptiveRanking.mixed
    public var selectedOnly = false
    public var facts: [FocusFact] = []
    public var questionOrder: AdaptiveQuestionOrder?
    public init() {}
}

private struct AdaptiveReview: Sendable {
    struct Entry: Sendable {
        var due: Int
        var rank: Int
        var turns: Int?
        var cleanFastAnswers = 0
        var repeatGap: Int { turns.map { max(2, 12 - $0 * 2) } ?? 6 }
    }
    let goal: Double
    let selectedOnly: Bool
    let shuffled: Bool
    let cycle: [ArithmeticQuestion]
    var cycleRemaining: [ArithmeticQuestion] = []
    var entries: [ArithmeticQuestion: Entry] = [:]

    init(goal: Double, facts: [QuestionPerformance], rules: [OperationRule], plan: AdaptiveTrainingPlan) {
        self.goal = goal
        selectedOnly = plan.selectedOnly
        shuffled = plan.questionOrder == .shuffled
        var seen: Set<ArithmeticQuestion> = []
        let selections = plan.facts.filter { $0.isIncluded && seen.insert($0.question).inserted }
        cycle = (0..<(selections.map(\.turns).max() ?? 0)).flatMap { pass in
            selections.filter { $0.turns > pass }.map(\.question)
        }
        for (index, fact) in facts.lazy.filter({ fact in rules.contains { fact.question.fits($0) } }).prefix(24).enumerated() {
            entries[fact.question] = Entry(due: 0, rank: index, turns: nil)
        }
        for (index, fact) in selections.enumerated() where rules.contains(where: { fact.question.fits($0) }) {
            entries[fact.question] = Entry(due: 0, rank: index, turns: fact.turns)
        }
    }

    mutating func take<R: RandomNumberGenerator>(at index: Int, avoiding previous: ArithmeticQuestion?,
                                                 using random: inout R) -> ArithmeticQuestion? {
        if selectedOnly {
            if cycleRemaining.isEmpty {
                cycleRemaining = shuffled ? cycle.shuffled(using: &random) : Array(cycle.reversed())
            }
            if shuffled, let last = cycleRemaining.indices.last, cycleRemaining[last] == previous,
               let different = cycleRemaining.lastIndex(where: { $0 != previous }) {
                cycleRemaining.swapAt(last, different)
            }
            return cycleRemaining.popLast()
        }
        guard index.isMultiple(of: 2) else { return nil }
        let due = entries.filter { $0.value.due <= index && $0.key != previous }
        func comesFirst(_ a: (key: ArithmeticQuestion, value: Entry), _ b: (key: ArithmeticQuestion, value: Entry)) -> Bool {
            (a.value.due, -(a.value.turns ?? 2), a.value.rank, a.key.displayText)
                < (b.value.due, -(b.value.turns ?? 2), b.value.rank, b.key.displayText)
        }
        let next = shuffled
            ? due.sorted(by: comesFirst).prefix(6).randomElement(using: &random)?.key
            : due.min(by: comesFirst)?.key
        if let next {
            let gap = entries[next]?.repeatGap ?? 6
            entries[next]?.due = index + gap
        }
        return next
    }

    mutating func record(_ question: ArithmeticQuestion, missed: Bool, seconds: Double?, at index: Int) {
        guard !selectedOnly else { return }
        let saved = entries[question]
        if missed || (seconds ?? 0) > goal {
            let gap = saved?.turns == nil ? (missed ? 3 : 5) : saved?.repeatGap ?? 6
            entries[question] = Entry(due: index + gap, rank: saved?.rank ?? 24, turns: saved?.turns)
        } else if var entry = saved, entry.turns == nil {
            entry.cleanFastAnswers += 1
            entries[question] = entry.cleanFastAnswers >= 2 ? nil : entry
        }
    }
}

public struct SpeedSummary: Equatable, Sendable {
    public let answers: Int
    public let average: Double?
    public let median: Double?
    public let slowEnd: Double?
    public let cleanAtGoal: Int
    public let unsolved: Int
    public let atGoal: Int
    public let tracked: Int
    public let firstTry: Int

    public init(questions: [SolvedQuestion], unsolvedMisses: Int = 0, goal: Double) {
        let times = questions.map(\.seconds).sorted()
        answers = times.count
        average = times.isEmpty ? nil : times.reduce(0, +) / Double(times.count)
        median = times.isEmpty ? nil : (times[(times.count - 1) / 2] + times[times.count / 2]) / 2
        slowEnd = times.isEmpty ? nil : times[Int(ceil(Double(times.count) * 0.9)) - 1]
        atGoal = times.filter { $0 <= goal }.count
        cleanAtGoal = questions.filter { $0.seconds <= goal && $0.firstTryCorrect == true }.count
        unsolved = unsolvedMisses
        tracked = questions.filter { $0.firstTryCorrect != nil }.count + unsolvedMisses
        firstTry = questions.filter { $0.firstTryCorrect == true }.count
    }
}

extension GameArchive {
    public func recentGames(for operation: MathOperation, adaptive: Bool? = nil, limit: Int = 12) -> [GameRecord] {
        Array(games.filter { game in
            (adaptive == nil || game.isAdaptive == adaptive) && game.preferences.rules.contains {
                $0.enabled && $0.operation == operation
            }
        }.prefix(max(0, limit)))
    }

    public static func strugglingFacts(in games: [GameRecord], operation: MathOperation, goal: Double) -> [QuestionPerformance] {
        rankedFacts(in: games, operation: operation, goal: goal, ranking: .mixed)
    }

    public static func rankedFacts(in games: [GameRecord], operation: MathOperation, goal: Double,
                                   ranking: AdaptiveRanking, includeAll: Bool = false) -> [QuestionPerformance] {
        var stats: [ArithmeticQuestion: QuestionPerformance] = [:]
        let hesitationThreshold = max(4, 2 * goal)
        for game in games {
            for solved in game.questions where solved.question.operation == operation {
                let question = solved.question
                stats[question, default: QuestionPerformance(question: question)].solved += 1
                stats[question]?.totalSeconds += solved.seconds
                if solved.seconds > goal { stats[question]?.slow += 1 }
                if solved.seconds >= hesitationThreshold { stats[question]?.hesitations += 1 }
                if solved.firstTryCorrect != nil { stats[question]?.tracked += 1 }
                if solved.firstTryCorrect == false { stats[question]?.misses += 1 }
            }
            for question in game.unsolvedMisses ?? [] where question.operation == operation {
                stats[question, default: QuestionPerformance(question: question)].misses += 1
                stats[question]?.unsolved += 1
                stats[question]?.tracked += 1
            }
        }
        func score(_ fact: QuestionPerformance) -> (Double, Double, Double) {
            let time = fact.averageSeconds ?? 0
            let misses = Double(fact.misses), unsolved = Double(fact.unsolved)
            switch ranking {
            case .mixed: return (2 * misses + unsolved + min(time / max(goal, 0.1), 5), unsolved, time)
            case .stuck: return (unsolved, Double(fact.hesitations), time)
            case .slowest: return (time, misses, unsolved)
            case .mostMissed: return (misses, time, unsolved)
            case .oftenSlow: return (Double(fact.slow), time, misses)
            case .lowestAccuracy: return (1 - (fact.firstTryRate ?? 1), Double(fact.tracked), time)
            }
        }
        func matchesRanking(_ fact: QuestionPerformance) -> Bool {
            switch ranking {
            case .mixed: return fact.misses > 0 || fact.slow > 0
            case .stuck: return fact.unsolved > 0 || fact.hesitations > 0
            case .slowest, .oftenSlow: return fact.slow > 0
            case .mostMissed, .lowestAccuracy: return fact.misses > 0
            }
        }
        return stats.values.filter { includeAll || matchesRanking($0) }.sorted {
            let lhs = score($0), rhs = score($1)
            return lhs == rhs ? $0.question.displayText < $1.question.displayText : lhs > rhs
        }
    }
}
