import Foundation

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

public struct ArithmeticQuestion: Equatable, Sendable {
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
    public private(set) var phase = SessionPhase.ready
    public private(set) var score = 0
    public private(set) var question: ArithmeticQuestion?
    public let preferences: PracticePreferences
    private var deadline: TimeInterval?
    private var pausedRemaining: TimeInterval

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
    public mutating func start<R: RandomNumberGenerator>(at now: TimeInterval, using random: inout R) throws {
        question = try QuestionGenerator.make(rules: preferences.rules, using: &random)
        score = 0
        phase = .running
        pausedRemaining = TimeInterval(preferences.durationSeconds)
        deadline = now + pausedRemaining
    }
    @discardableResult public mutating func update(at now: TimeInterval) -> Bool {
        guard phase == .running, remaining(at: now) <= 0 else { return false }
        finish()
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
    public mutating func finish() {
        phase = .finished
        pausedRemaining = 0
        deadline = nil
    }
    public mutating func submit<R: RandomNumberGenerator>(_ text: String, at now: TimeInterval,
                                                         using random: inout R) throws -> AnswerResult {
        guard phase == .running else { return .ignored }
        guard !update(at: now) else { return .expired }
        guard !text.isEmpty, text.utf8.allSatisfy({ (48...57).contains($0) }),
              let value = Int(text), value == question?.answer else { return .incorrect }
        let next = try QuestionGenerator.make(rules: preferences.rules, avoiding: question, using: &random)
        score += 1
        question = next
        return .advanced
    }
}
