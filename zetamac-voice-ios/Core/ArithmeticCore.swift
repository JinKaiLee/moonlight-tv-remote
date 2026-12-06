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
    case raised, system
    public var id: String { rawValue }
    public var title: String { self == .raised ? "Raised circles" : "iOS keypad" }
}

public struct AnswerInputPreferences: Codable, Equatable, Sendable {
    public var style = AnswerKeypadStyle.raised
    public var elevation = 0.95
    public init() {}
}

// Protect the question and bottom controls while positioning the keys higher.
public struct KeypadPlacement: Equatable, Sendable {
    public let diameter: Double
    public let columnGap: Double
    public let rowGap: Double
    public let bottomGap: Double
    public var width: Double { diameter * 3 + columnGap * 2 }
    public var height: Double { diameter * 4 + rowGap * 3 }
    public init(width: Double, height: Double, elevation: Double, spaceAbove: Double = 180) {
        diameter = min(76, max(44, (width - 100) / 3), max(44, (height - 320) / 4))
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
        if !(1...3_600).contains(durationSeconds) { messages.append("Choose a duration from 1 to 3,600 seconds.") }
        if !rules.contains(where: \.enabled) { messages.append("Enable at least one operation.") }
        if Set(rules.map(\.operation)).count != rules.count { messages.append("An operation appears more than once.") }
        for rule in rules where rule.enabled {
            if let message = rule.validationMessage { messages.append("\(rule.operation.title): \(message)") }
        }
        return messages
    }
}

public struct ArithmeticQuestion: Codable, Equatable, Sendable {
    public let operation: MathOperation
    public let left: Int
    public let right: Int
    public let answer: Int
    public var displayText: String { "\(left) \(operation.symbol) \(right)" }
    public var spokenText: String { "\(left) \(operation.spokenOperator) \(right)" }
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
            switch rule.operation {
            case .addition:
                result = .init(operation: .addition, left: first, right: second, answer: first + second)
            case .subtraction:
                result = .init(operation: .subtraction, left: first + second, right: second, answer: first)
            case .multiplication:
                result = .init(operation: .multiplication, left: first, right: second, answer: first * second)
            case .division:
                result = .init(operation: .division, left: first * second, right: second, answer: first)
            }
            if result != previous { break }
        }
        return result
    }
}

public enum SessionPhase: String, Equatable, Sendable { case ready, running, paused, finished }
public enum AnswerResult: Equatable { case advanced, incorrect, ignored, expired }

public struct PracticeSession: Sendable {
    public let id = UUID()
    public private(set) var phase = SessionPhase.ready
    public private(set) var score = 0
    public private(set) var question: ArithmeticQuestion?
    public let preferences: PracticePreferences
    public private(set) var answeredQuestions: [SolvedQuestion] = []
    private var finishedElapsed: TimeInterval = 0
    private var lastAnswerElapsed: TimeInterval = 0
    private var deadline: TimeInterval?
    private var pausedRemaining: TimeInterval
    public private(set) var preparedQuestion: ArithmeticQuestion?

    public init(preferences: PracticePreferences) throws {
        guard preferences.validationMessages.isEmpty else { throw PracticeError.invalidConfiguration }
        self.preferences = preferences
        pausedRemaining = TimeInterval(preferences.durationSeconds)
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
        question = try QuestionGenerator.make(rules: preferences.rules, using: &random)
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
    public mutating func finish(at now: TimeInterval) {
        guard phase != .finished else { return }
        finishedElapsed = elapsed(at: now)
        phase = .finished
        pausedRemaining = 0
        deadline = nil
    }
    public mutating func prepareNextQuestion<R: RandomNumberGenerator>(using random: inout R) throws -> ArithmeticQuestion? {
        guard phase == .running else { return nil }
        if preparedQuestion == nil {
            preparedQuestion = try QuestionGenerator.make(rules: preferences.rules, avoiding: question, using: &random)
        }
        return preparedQuestion
    }

    public mutating func submit<R: RandomNumberGenerator>(_ text: String, at now: TimeInterval,
                                                         using random: inout R) throws -> AnswerResult {
        guard phase == .running else { return .ignored }
        guard !update(at: now) else { return .expired }
        guard !text.isEmpty, text.utf8.allSatisfy({ (48...57).contains($0) }),
              let value = Int(text), value == question?.answer else { return .incorrect }
        let next = try preparedQuestion ?? QuestionGenerator.make(rules: preferences.rules, avoiding: question, using: &random)
        let elapsed = self.elapsed(at: now)
        if let question {
            answeredQuestions.append(SolvedQuestion(question: question, seconds: max(0, elapsed - lastAnswerElapsed)))
        }
        lastAnswerElapsed = elapsed
        score += 1
        question = next
        preparedQuestion = nil
        return .advanced
    }
}

public struct SolvedQuestion: Codable, Equatable, Sendable {
    public let question: ArithmeticQuestion
    public let seconds: TimeInterval
    public init(question: ArithmeticQuestion, seconds: TimeInterval) {
        self.question = question
        self.seconds = seconds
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
        games.filter { $0.preferences.challengeKey == preferences.challengeKey }.map(\.score).max()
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
