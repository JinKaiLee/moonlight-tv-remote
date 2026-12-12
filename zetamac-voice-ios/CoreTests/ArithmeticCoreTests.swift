import XCTest
@testable import ArithmeticCore

private struct SeededRandom: RandomNumberGenerator {
    var state: UInt64 = 0xA11CE
    mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var value = state
        value = (value ^ (value >> 30)) &* 0xbf58476d1ce4e5b9
        value = (value ^ (value >> 27)) &* 0x94d049bb133111eb
        return value ^ (value >> 31)
    }
}

final class ArithmeticCoreTests: XCTestCase {
    func testAutomaticVoicePrefersQualityAndThenEnglishDialect() {
        let standard = InstalledVoice(id: "standard", name: "A Voice", language: "en-US", quality: .standard, isNovelty: false)
        let enhanced = InstalledVoice(id: "enhanced", name: "B Voice", language: "en-US", quality: .enhanced, isNovelty: false)
        let novelty = InstalledVoice(id: "novelty", name: "Novelty", language: "en-US", quality: .premium, isNovelty: true)
        let premiumUS = InstalledVoice(id: "us", name: "D Voice", language: "en-US", quality: .premium, isNovelty: false)
        let premiumGB = InstalledVoice(id: "gb", name: "C Voice", language: "en-GB", quality: .premium, isNovelty: false)
        XCTAssertNil(InstalledVoice.automaticChoice(in: [standard, novelty], preferredLanguage: "en-US"))
        XCTAssertEqual(InstalledVoice.automaticChoice(in: [standard, novelty, enhanced], preferredLanguage: "en-US"), enhanced)
        XCTAssertEqual(InstalledVoice.automaticChoice(in: [standard, novelty, enhanced, premiumGB, premiumUS], preferredLanguage: "en-US"), premiumUS)
    }
    func testRaisedKeypadFitsTheIPhoneAndMovesWithoutShrinkingTouchTargets() throws {
        let low = KeypadPlacement(width: 393, height: 705, elevation: 0)
        let high = KeypadPlacement(width: 393, height: 705, elevation: 1)
        XCTAssertEqual(high.diameter, 76)
        XCTAssertEqual(high.width, 280)
        XCTAssertGreaterThan(high.bottomGap, low.bottomGap + 70)
        XCTAssertEqual(high.height, low.height)
        XCTAssertGreaterThanOrEqual(705 - high.bottomGap - high.height, 180)
        for size in [(320.0, 454.0), (375, 579), (393, 705), (430, 755)] {
            let placement = KeypadPlacement(width: size.0, height: size.1, elevation: 1)
            XCTAssertGreaterThanOrEqual(placement.diameter, 44)
            XCTAssertLessThanOrEqual(placement.width, size.0 - 48)
            XCTAssertLessThanOrEqual(placement.height + placement.bottomGap + 180, size.1 + 1)
        }
        XCTAssertEqual(KeypadPlacement(width: 393, height: 705, elevation: -100), low)
        XCTAssertEqual(KeypadPlacement(width: 393, height: 705, elevation: 100), high)
        let flowLow = KeypadPlacement(width: 393, height: 705, elevation: 0.1, spaceAbove: 218)
        let flowHigh = KeypadPlacement(width: 393, height: 705, elevation: 0.95, spaceAbove: 218)
        XCTAssertGreaterThan(flowHigh.bottomGap, flowLow.bottomGap + 30)
        XCTAssertGreaterThanOrEqual(705 - flowHigh.height - flowHigh.bottomGap, 218)
    }
    func testKeypadPreferencesRoundTripSeparatelyFromGameDifficulty() throws {
        var preferences = AnswerInputPreferences()
        XCTAssertEqual(preferences.style, .raised)
        preferences.elevation = 0.2
        preferences.style = .system
        let saved = try JSONEncoder().encode(preferences)
        XCTAssertEqual(try JSONDecoder().decode(AnswerInputPreferences.self, from: saved), preferences)
    }
    func testCustomKeypadFitsExactDimensionsAndSavesBothLayouts() throws {
        let older = Data(#"{"style":"system","elevation":0.2}"#.utf8)
        var preferences = try JSONDecoder().decode(AnswerInputPreferences.self, from: older)
        XCTAssertEqual(preferences.style, .system)
        XCTAssertEqual(preferences.elevation, 0.2)
        XCTAssertEqual(preferences[.raised], KeypadDimensions())
        preferences[.raised].keyWidth = 62
        preferences[.rectangular].keyWidth = 96
        preferences[.rectangular].keyHeight = 50
        preferences[.rectangular].columnGap = 8
        preferences[.rectangular].rowGap = 7
        preferences[.rectangular].bottomGap = 100
        let saved = try JSONEncoder().encode(preferences)
        XCTAssertEqual(try JSONDecoder().decode(AnswerInputPreferences.self, from: saved), preferences)
        let circle = KeypadPlacement(width: 393, height: 700, elevation: 0.5,
                                     dimensions: preferences[.raised])
        XCTAssertEqual(circle.diameter, 62)
        XCTAssertEqual(circle.keyHeight, 62)
        let rectangle = KeypadPlacement(width: 393, height: 700, elevation: 0.5,
                                        style: .rectangular, dimensions: preferences[.rectangular])
        XCTAssertEqual(rectangle.width, 304)
        XCTAssertEqual(rectangle.height, 221)
        XCTAssertEqual(rectangle.bottomGap, 100)
        let compact = KeypadPlacement(width: 320, height: 454, elevation: 1, spaceAbove: 218,
                                      style: .rectangular, dimensions: preferences[.rectangular])
        XCTAssertLessThanOrEqual(compact.width, 272)
        XCTAssertLessThanOrEqual(compact.height + compact.bottomGap + 218, 454)
    }
    func testEveryOperationHonorsItsRangesAndEquation() throws {
        var random = SeededRandom()
        for operation in MathOperation.allCases {
            let rule = OperationRule(operation: operation, firstMinimum: 3, firstMaximum: 17,
                                     secondMinimum: 2, secondMaximum: 11)
            for _ in 0..<2_000 {
                let q = try QuestionGenerator.make(rules: [rule], using: &random)
                XCTAssertEqual(q.operation, operation)
                switch operation {
                case .addition:
                    XCTAssertTrue((3...17).contains(q.left)); XCTAssertTrue((2...11).contains(q.right))
                    XCTAssertEqual(q.answer, q.left + q.right)
                case .subtraction:
                    XCTAssertTrue((3...17).contains(q.answer)); XCTAssertTrue((2...11).contains(q.right))
                    XCTAssertEqual(q.left - q.right, q.answer)
                case .multiplication:
                    XCTAssertTrue((3...17).contains(q.left)); XCTAssertTrue((2...11).contains(q.right))
                    XCTAssertEqual(q.answer, q.left * q.right)
                case .division:
                    XCTAssertTrue((3...17).contains(q.answer)); XCTAssertTrue((2...11).contains(q.right))
                    XCTAssertEqual(q.left % q.right, 0); XCTAssertEqual(q.left / q.right, q.answer)
                }
            }
        }
    }
    func testDisabledOperationsAreNeverChosen() throws {
        var prefs = PracticePreferences()
        for index in prefs.rules.indices { prefs.rules[index].enabled = prefs.rules[index].operation == .division }
        var random = SeededRandom()
        for _ in 0..<200 { XCTAssertEqual(try QuestionGenerator.make(rules: prefs.rules, using: &random).operation, .division) }
    }
    func testInvalidRulesFailBeforeConstructingARandomRange() {
        var random = SeededRandom()
        let badRules = [
            OperationRule(operation: .addition, firstMinimum: 4, firstMaximum: 2, secondMinimum: 1, secondMaximum: 2),
            OperationRule(operation: .division, firstMinimum: 1, firstMaximum: 2, secondMinimum: 0, secondMaximum: 2),
            OperationRule(operation: .addition, firstMinimum: 0, firstMaximum: 10_000, secondMinimum: 1, secondMaximum: 2)
        ]
        for rule in badRules { XCTAssertThrowsError(try QuestionGenerator.make(rules: [rule], using: &random)) }
        XCTAssertThrowsError(try QuestionGenerator.make(rules: [], using: &random))
    }
    func testSingleQuestionRangeAndZeroDoNotHang() throws {
        var random = SeededRandom()
        let rule = OperationRule(operation: .division, firstMinimum: 0, firstMaximum: 0, secondMinimum: 7, secondMaximum: 7)
        let first = try QuestionGenerator.make(rules: [rule], using: &random)
        let next = try QuestionGenerator.make(rules: [rule], avoiding: first, using: &random)
        XCTAssertEqual(first, next); XCTAssertEqual(next.answer, 0); XCTAssertEqual(next.right, 7)
    }
    func testCorrectAnswerAdvancesImmediatelyAndWrongInputDoesNot() throws {
        var random = SeededRandom()
        var session = try PracticeSession(preferences: PracticePreferences())
        try session.start(at: 100, using: &random)
        let original = try XCTUnwrap(session.question)
        for wrong in ["", "abc", "1x", "-1", "99999999999999999999999999999"] {
            XCTAssertEqual(try session.submit(wrong, at: 101, using: &random), .incorrect)
            XCTAssertEqual(session.score, 0); XCTAssertEqual(session.question, original)
        }
        XCTAssertEqual(try session.submit(String(original.answer), at: 101, using: &random), .advanced)
        XCTAssertEqual(session.score, 1); XCTAssertNotNil(session.question)
        XCTAssertNotEqual(session.question, original)
    }
    func testDeadlineRejectsLateAnswerAndTimerDoesNotDrift() throws {
        var prefs = PracticePreferences(); prefs.durationSeconds = 10
        var random = SeededRandom()
        var session = try PracticeSession(preferences: prefs)
        try session.start(at: 100, using: &random)
        XCTAssertEqual(session.displayedSeconds(at: 100), 10)
        XCTAssertEqual(session.displayedSeconds(at: 106.4), 4)
        let answer = String(try XCTUnwrap(session.question).answer)
        XCTAssertEqual(try session.submit(answer, at: 110, using: &random), .expired)
        XCTAssertEqual(session.score, 0); XCTAssertEqual(session.phase, .finished)
        XCTAssertEqual(session.displayedSeconds(at: 500), 0)
    }
    func testPreparedQuestionIsTheOneShownAfterTheCorrectAnswer() throws {
        var random = SeededRandom()
        var session = try PracticeSession(preferences: PracticePreferences())
        try session.start(at: 0, using: &random)
        let first = try XCTUnwrap(session.question)
        let next = try XCTUnwrap(session.prepareNextQuestion(using: &random))
        XCTAssertNotEqual(first, next)
        XCTAssertEqual(try session.submit("", at: 1, using: &random), .incorrect)
        XCTAssertEqual(session.question, first)
        XCTAssertEqual(try session.prepareNextQuestion(using: &random), next)
        XCTAssertEqual(try session.submit(String(first.answer), at: 2, using: &random), .advanced)
        XCTAssertEqual(session.question, next)
        XCTAssertEqual(session.score, 1)
        XCTAssertNotEqual(try session.prepareNextQuestion(using: &random), next)
    }
    func testPausePreservesExactRemainingTimeAndBlocksAnswers() throws {
        var random = SeededRandom()
        var session = try PracticeSession(preferences: PracticePreferences())
        try session.start(at: 50, using: &random)
        session.pause(at: 60.25)
        XCTAssertEqual(session.phase, .paused)
        XCTAssertEqual(session.remaining(at: 9_999), 109.75, accuracy: 0.00001)
        let answer = String(try XCTUnwrap(session.question).answer)
        XCTAssertEqual(try session.submit(answer, at: 61, using: &random), .ignored)
        session.resume(at: 1_000)
        XCTAssertEqual(session.phase, .running)
        XCTAssertEqual(session.remaining(at: 1_010), 99.75, accuracy: 0.00001)
        XCTAssertTrue(session.update(at: 1_109.75)); XCTAssertEqual(session.phase, .finished)
    }
    func testSpeechContainsOnlyTheQuestion() throws {
        var random = SeededRandom()
        for operation in MathOperation.allCases {
            let rule = OperationRule(operation: operation, firstMinimum: 8, firstMaximum: 8, secondMinimum: 2, secondMaximum: 2)
            let q = try QuestionGenerator.make(rules: [rule], using: &random)
            XCTAssertEqual(q.spokenText, "\(q.left) \(operation.spokenOperator) \(q.right)")
            XCTAssertFalse(q.spokenText.contains("score")); XCTAssertFalse(q.spokenText.contains("timer"))
        }
    }
    func testPreferencesRoundTripRetainsEverySetting() throws {
        var prefs = PracticePreferences()
        prefs.durationSeconds = 73; prefs.automaticSpeech = false
        prefs.voiceIdentifier = "example.installed.voice"; prefs.speechRate = 0.61; prefs.speechVolume = 0.37
        prefs.appearance = .dark; prefs.rules[0].firstMaximum = 45; prefs.rules[1].enabled = false
        XCTAssertEqual(try JSONDecoder().decode(PracticePreferences.self, from: JSONEncoder().encode(prefs)), prefs)
    }
    func testConfigurationRequiresAnOperationAndValidDuration() {
        var prefs = PracticePreferences()
        for i in prefs.rules.indices { prefs.rules[i].enabled = false }
        XCTAssertThrowsError(try PracticeSession(preferences: prefs))
        prefs.rules[0].enabled = true; prefs.durationSeconds = 0
        XCTAssertThrowsError(try PracticeSession(preferences: prefs))
    }
    private func game(score: Int, preferences: PracticePreferences = PracticePreferences(), date: Date = Date(timeIntervalSince1970: 1000)) throws -> GameRecord {
        var random = SeededRandom()
        var session = try PracticeSession(preferences: preferences)
        try session.start(at: 100, using: &random)
        for index in 0..<score {
            let answer = String(try XCTUnwrap(session.question).answer)
            XCTAssertEqual(try session.submit(answer, at: 101 + Double(index), using: &random), .advanced)
        }
        session.finish(at: 102 + Double(score))
        return GameRecord(session: session, date: date)
    }
    func testSavedQuestionTimesAndSessionDurationExcludePauses() throws {
        var random = SeededRandom()
        var session = try PracticeSession(preferences: PracticePreferences())
        try session.start(at: 100, using: &random)
        let first = try XCTUnwrap(session.question)
        XCTAssertEqual(try session.submit(String(first.answer), at: 101, using: &random), .advanced)
        session.pause(at: 103)
        session.resume(at: 203)
        let second = try XCTUnwrap(session.question)
        XCTAssertEqual(try session.submit(String(second.answer), at: 205, using: &random), .advanced)
        session.finish(at: 207)
        session.finish(at: 900)
        let saved = GameRecord(session: session)
        XCTAssertEqual(saved.score, 2)
        XCTAssertEqual(saved.elapsedSeconds, 7, accuracy: 0.00001)
        XCTAssertFalse(saved.completed)
        XCTAssertEqual(saved.questions.map(\.question), [first, second])
        XCTAssertEqual(saved.questions[0].seconds, 1, accuracy: 0.00001)
        XCTAssertEqual(saved.questions[1].seconds, 4, accuracy: 0.00001)
        XCTAssertEqual(saved.answersPerMinute, 120.0 / 7, accuracy: 0.00001)
    }
    func testExpiredSessionSavesFullDurationAndZeroScoreSafely() throws {
        var random = SeededRandom()
        var preferences = PracticePreferences(); preferences.durationSeconds = 5
        var session = try PracticeSession(preferences: preferences)
        try session.start(at: 100, using: &random)
        XCTAssertTrue(session.update(at: 108))
        let saved = GameRecord(session: session)
        XCTAssertEqual(saved.elapsedSeconds, 5)
        XCTAssertTrue(saved.completed)
        XCTAssertEqual(saved.answersPerMinute, 0)
        XCTAssertNil(saved.averageAnswerSeconds)
    }
    func testBestScoresMatchDurationAndRangesButIgnoreVoiceAndDisabledRules() throws {
        var archive = GameArchive()
        let original = try game(score: 2)
        archive.insert(original)
        var preferences = original.preferences
        preferences.voiceIdentifier = "different.voice"
        preferences.automaticSpeech = false
        preferences.appearance = .dark
        preferences.rules.reverse()
        XCTAssertEqual(archive.best(for: preferences), 2)
        preferences.durationSeconds = 60
        XCTAssertNil(archive.best(for: preferences))
        preferences.durationSeconds = 120
        preferences.rules[0].firstMaximum += 1
        XCTAssertNil(archive.best(for: preferences))
        var single = PracticePreferences()
        single.rules[1].enabled = false
        archive.insert(try game(score: 1, preferences: single))
        single.rules[1].firstMaximum += 10
        XCTAssertEqual(archive.best(for: single), 1)
    }
    func testHistoryIsDeduplicatedAndSurvivesARealStoreReload() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("History.json")
        let store = GameHistoryStore(url: url)
        XCTAssertEqual(try store.load(), GameArchive())
        let older = try game(score: 2)
        let newer = try game(score: 3, date: Date(timeIntervalSince1970: 2000))
        var archive = GameArchive()
        archive.insert(older); archive.insert(newer); archive.insert(newer)
        XCTAssertEqual(archive.games.map(\.id), [newer.id, older.id])
        XCTAssertEqual(archive.totalAnswers, 5)
        try store.save(archive)
        XCTAssertEqual(try GameHistoryStore(url: url).load(), archive)
        let damaged = Data("unreadable history".utf8)
        try damaged.write(to: url)
        XCTAssertThrowsError(try store.load())
        XCTAssertEqual(try Data(contentsOf: url), damaged)
    }

    func testTypingPrefixAndRepeatedWrongEditsCountAsAtMostOneMiss() throws {
        var prefs = PracticePreferences()
        prefs.rules = [.init(operation: .addition, firstMinimum: 6, firstMaximum: 6, secondMinimum: 6, secondMaximum: 6)]
        var random = SeededRandom()
        var session = try PracticeSession(preferences: prefs)
        try session.start(at: 0, using: &random)
        _ = try session.submit("1", at: 0.2, using: &random)
        _ = try session.submit("12", at: 0.8, using: &random)
        for entry in ["1", "13", "1", "14", "", "12"] { _ = try session.submit(entry, at: 2, using: &random) }
        session.finish(at: 3)
        let game = GameRecord(session: session)
        XCTAssertEqual(game.questions.map(\.firstTryCorrect), [true, false])
        let facts = GameArchive.strugglingFacts(in: [game], operation: .addition, goal: 1)
        XCTAssertEqual(facts.first?.misses, 1)
        let speed = SpeedSummary(questions: game.questions, goal: 1)
        XCTAssertEqual(speed.atGoal, 1)
        XCTAssertEqual(speed.cleanAtGoal, 1)
        XCTAssertEqual(try XCTUnwrap(speed.slowEnd), 1.2, accuracy: 0.00001)
        XCTAssertEqual(speed.firstTry, 1)
        XCTAssertEqual(speed.tracked, 2)
    }

    func testFirstTryStreakSurvivesPartialInputAndBreaksOnWrongAnswerOrSkip() throws {
        var prefs = PracticePreferences()
        prefs.rules = [.init(operation: .addition, firstMinimum: 6, firstMaximum: 6, secondMinimum: 6, secondMaximum: 6)]
        var random = SeededRandom()
        var session = try PracticeSession(preferences: prefs, adaptiveGoalSeconds: 1)
        try session.start(at: 0, using: &random)
        XCTAssertEqual(try session.submit("12", at: 1, using: &random), .advanced)
        XCTAssertEqual(try session.submit("1", at: 2, using: &random), .incorrect)
        XCTAssertEqual(try session.submit("13", at: 2, countsAsAttempt: false, using: &random), .incorrect)
        XCTAssertEqual(session.streak.current, 1)
        XCTAssertEqual(try session.submit("12", at: 3, using: &random), .advanced)
        XCTAssertEqual(session.streak.current, 2)
        XCTAssertEqual(try session.submit("13", at: 4, using: &random), .wrong)
        XCTAssertEqual(session.streak.current, 0)
        XCTAssertEqual(try session.submit("12", at: 5, using: &random), .advanced)
        XCTAssertEqual(session.streak.current, 0)
        XCTAssertEqual(try session.submit("12", at: 6, using: &random), .advanced)
        XCTAssertEqual(session.streak.current, 1)
        XCTAssertEqual(try session.skip(at: 7, using: &random), .advanced)
        XCTAssertEqual(session.streak.current, 0)
        session.finish(at: 8)
        XCTAssertEqual(GameRecord(session: session).bestAnswerStreak, 2)
        XCTAssertEqual(try JSONDecoder().decode(AnswerStreak.self, from: JSONEncoder().encode(session.streak)), session.streak)
    }

    func testStreakModeAndChangingTrackingDuringARound() throws {
        let expected: [(StreakMode, Bool, Bool)] = [
            (.off, false, false), (.practice, true, false), (.adaptive, false, true), (.both, true, true)
        ]
        for (mode, practice, adaptive) in expected {
            XCTAssertEqual(mode.includes(adaptive: false), practice)
            XCTAssertEqual(mode.includes(adaptive: true), adaptive)
        }
        var prefs = PracticePreferences()
        prefs.rules = [.init(operation: .addition, firstMinimum: 1, firstMaximum: 1, secondMinimum: 1, secondMaximum: 1)]
        var random = SeededRandom()
        var session = try PracticeSession(preferences: prefs, adaptiveGoalSeconds: 1, tracksStreak: false)
        try session.start(at: 0, using: &random)
        XCTAssertEqual(try session.submit("2", at: 1, using: &random), .advanced)
        XCTAssertEqual(session.score, 1)
        XCTAssertNil(GameRecord(session: session).bestAnswerStreak)

        session.setStreakTracking(true)
        _ = try session.submit("2", at: 2, using: &random)
        session.setStreakTracking(false)
        XCTAssertEqual(try session.submit("3", at: 3, using: &random), .wrong)
        _ = try session.skip(at: 4, using: &random)
        XCTAssertEqual(session.streak.current, 1)
        session.setStreakTracking(true)
        _ = try session.submit("2", at: 5, using: &random)
        XCTAssertEqual(session.streak.current, 2)
        XCTAssertEqual(GameRecord(session: session).bestAnswerStreak, 2)
    }

    func testSelectedDrillNeverAddsOtherQuestionsAndHonorsWeight() throws {
        let most = try XCTUnwrap(ArithmeticQuestion.fact(.addition, left: 97, right: 97))
        let least = try XCTUnwrap(ArithmeticQuestion.fact(.division, left: 24, right: 3))
        var plan = AdaptiveTrainingPlan()
        plan.selectedOnly = true
        XCTAssertThrowsError(try PracticeSession(preferences: PracticePreferences(), adaptiveGoalSeconds: 1, adaptivePlan: plan))
        let excluded = try XCTUnwrap(ArithmeticQuestion.fact(.addition, left: 5, right: 6))
        plan.facts = [FocusFact(question: most, customTurns: 7), FocusFact(question: least, frequency: .least),
                      FocusFact(question: excluded, excludedFromSelectedDrill: true)]
        var drill = try PracticeSession(preferences: PracticePreferences(), adaptiveGoalSeconds: 1, adaptivePlan: plan)
        var random = SeededRandom()
        try drill.start(at: 0, using: &random)
        var counts: [ArithmeticQuestion: Int] = [:]
        for step in 1...24 {
            let current = try XCTUnwrap(drill.question)
            counts[current, default: 0] += 1
            let next = try drill.prepareNextQuestion(using: &random)
            if step.isMultiple(of: 3) {
                XCTAssertEqual(try drill.skip(at: Double(step), using: &random), .advanced)
            } else {
                XCTAssertEqual(try drill.submit(String(current.answer), at: Double(step), using: &random), .advanced)
            }
            XCTAssertEqual(drill.question, next)
        }
        XCTAssertEqual(counts, [most: 21, least: 3])
        let saved = try JSONDecoder().decode(AdaptiveTrainingPlan.self, from: JSONEncoder().encode(plan))
        XCTAssertEqual(saved.facts.map(\.turns), [7, 1, 2])
        XCTAssertEqual(saved.facts.map(\.isIncluded), [true, true, false])
    }

    func testAdaptiveShuffleChangesOrderAndPreservesEachCycle() throws {
        let questions = try (2...6).map { try XCTUnwrap(ArithmeticQuestion.fact(.addition, left: $0, right: 7)) }
        let ordered = questions + [questions[0], questions[2]]
        func sequence(_ order: AdaptiveQuestionOrder, seed: UInt64) throws -> [ArithmeticQuestion] {
            var plan = AdaptiveTrainingPlan()
            plan.selectedOnly = true
            plan.questionOrder = order
            plan.facts = questions.enumerated().map { index, question in
                FocusFact(question: question, customTurns: [0, 2].contains(index) ? 2 : 1)
            }
            var session = try PracticeSession(preferences: PracticePreferences(), adaptiveGoalSeconds: 1, adaptivePlan: plan)
            var random = SeededRandom(state: seed)
            try session.start(at: 0, using: &random)
            return try (1...14).map { step in
                let question = try XCTUnwrap(session.question)
                let preview = try session.prepareNextQuestion(using: &random)
                _ = try session.submit(String(question.answer), at: Double(step), using: &random)
                XCTAssertEqual(session.question, preview)
                return question
            }
        }
        XCTAssertEqual(try sequence(.inOrder, seed: 1), ordered + ordered)
        let shuffled = try sequence(.shuffled, seed: 1)
        XCTAssertNotEqual(shuffled, try sequence(.shuffled, seed: 93))
        for cycle in [shuffled.prefix(7), shuffled.suffix(7)] {
            XCTAssertEqual(cycle.sorted { $0.left < $1.left }, ordered.sorted { $0.left < $1.left })
        }
    }

    func testAdaptiveInOrderWalksThroughTheConfiguredRange() throws {
        var prefs = PracticePreferences()
        prefs.rules = [.init(operation: .subtraction, firstMinimum: 2, firstMaximum: 3, secondMinimum: 7, secondMaximum: 8)]
        var plan = AdaptiveTrainingPlan()
        plan.questionOrder = .inOrder
        var session = try PracticeSession(preferences: prefs, adaptiveGoalSeconds: 1, adaptivePlan: plan)
        var random = SeededRandom()
        try session.start(at: 0, using: &random)
        let asked = try (1...5).map { step in
            let question = try XCTUnwrap(session.question)
            _ = try session.submit(String(question.answer), at: Double(step), using: &random)
            return question.displayText
        }
        XCTAssertEqual(asked, ["9 − 7", "10 − 8", "10 − 7", "11 − 8", "9 − 7"])
    }

    func testAdaptiveRankingDistinguishesStuckSlowAndMissed() throws {
        let slow = try XCTUnwrap(ArithmeticQuestion.fact(.addition, left: 2, right: 3))
        let missed = try XCTUnwrap(ArithmeticQuestion.fact(.addition, left: 4, right: 5))
        let stuck = try XCTUnwrap(ArithmeticQuestion.fact(.addition, left: 6, right: 7))
        var plan = AdaptiveTrainingPlan()
        plan.selectedOnly = true
        plan.facts = [slow, missed, stuck].map { FocusFact(question: $0) }
        var drill = try PracticeSession(preferences: PracticePreferences(), adaptiveGoalSeconds: 1, adaptivePlan: plan)
        var random = SeededRandom()
        var now = 0.0
        try drill.start(at: now, using: &random)
        for step in 1...12 {
            let current = try XCTUnwrap(drill.question)
            now += current == slow ? 4 : 0.5
            if current == stuck && step < 10 {
                _ = try drill.skip(at: now, using: &random)
            } else {
                if current == missed { _ = try drill.submit("0", at: now, using: &random) }
                _ = try drill.submit(String(current.answer), at: now, using: &random)
            }
        }
        drill.finish(at: now)
        let game = GameRecord(session: drill)
        let decoded = try JSONDecoder().decode(GameRecord.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(decoded.adaptivePlan, plan)
        XCTAssertEqual(GameArchive.rankedFacts(in: [game], operation: .addition, goal: 1, ranking: .stuck).first?.question, stuck)
        XCTAssertEqual(GameArchive.rankedFacts(in: [game], operation: .addition, goal: 1, ranking: .slowest).first?.question, slow)
        XCTAssertEqual(GameArchive.rankedFacts(in: [game], operation: .addition, goal: 1, ranking: .mostMissed).first?.question, missed)
        XCTAssertEqual(GameArchive.rankedFacts(in: [game], operation: .addition, goal: 1, ranking: .oftenSlow).map(\.question), [slow])
        XCTAssertEqual(GameArchive.rankedFacts(in: [game], operation: .addition, goal: 1, ranking: .lowestAccuracy).first?.question, missed)
    }

    func testTimeoutRecordsUnansweredStallButNotAFreshQuestion() throws {
        var prefs = PracticePreferences()
        prefs.durationSeconds = 30
        var random = SeededRandom()
        var session = try PracticeSession(preferences: prefs, adaptiveGoalSeconds: 1)
        try session.start(at: 0, using: &random)
        let stuck = try XCTUnwrap(session.question)
        XCTAssertTrue(session.update(at: 30))
        XCTAssertEqual(session.unsolvedMisses, [stuck])

        try session.start(at: 100, using: &random)
        let answered = try XCTUnwrap(session.question)
        XCTAssertEqual(try session.submit(String(answered.answer), at: 129, using: &random), .advanced)
        XCTAssertTrue(session.update(at: 130))
        XCTAssertTrue(session.unsolvedMisses.isEmpty)
    }

    func testAdaptiveRevisitsMissesWithSpacingAndKeepsClassicScoresSeparate() throws {
        var prefs = PracticePreferences()
        prefs.rules = [.init(operation: .addition, firstMinimum: 2, firstMaximum: 100, secondMinimum: 2, secondMaximum: 100)]
        var random = SeededRandom()
        var session = try PracticeSession(preferences: prefs, adaptiveGoalSeconds: 1)
        try session.start(at: 10, using: &random)
        let missed = try XCTUnwrap(session.question)
        let preview = try session.prepareNextQuestion(using: &random)
        XCTAssertEqual(try session.skip(at: 10.4, using: &random), .advanced)
        XCTAssertEqual(session.question, preview)
        XCTAssertEqual(session.score, 0)
        for index in 1...3 {
            let question = try XCTUnwrap(session.question)
            XCTAssertNotEqual(question, missed)
            _ = try session.prepareNextQuestion(using: &random)
            _ = try session.submit(String(question.answer), at: 10.4 + 0.5 * Double(index), using: &random)
        }
        XCTAssertEqual(session.question, missed)
        session.finish(at: 12)
        let game = GameRecord(session: session)
        XCTAssertEqual(game.unsolvedMisses, [missed])
        XCTAssertEqual(game.questions[0].seconds, 0.5, accuracy: 0.00001)
        XCTAssertNil(GameArchive(games: [game]).best(for: prefs))
        let ranked = GameArchive.strugglingFacts(in: [game], operation: .addition, goal: 1)
        XCTAssertEqual(ranked.first?.question, missed)
        var nextSession = try PracticeSession(preferences: prefs, adaptiveGoalSeconds: 1, reviewFacts: ranked)
        try nextSession.start(at: 0, using: &random)
        XCTAssertEqual(nextSession.question, missed)
    }

    func testOldHistoryDecodesWithoutInventingFirstTryAccuracy() throws {
        let archive = GameArchive(games: [try game(score: 3)])
        let oldData = try JSONEncoder().encode(archive)
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: oldData) as? [String: Any])
        var games = try XCTUnwrap(original["games"] as? [[String: Any]])
        var answers = try XCTUnwrap(games[0]["questions"] as? [[String: Any]])
        for index in answers.indices { answers[index].removeValue(forKey: "firstTryCorrect") }
        games[0]["questions"] = answers
        let restored = try JSONDecoder().decode(GameArchive.self, from: JSONSerialization.data(withJSONObject: ["games": games]))
        XCTAssertEqual(restored.games.first?.score, 3)
        XCTAssertEqual(SpeedSummary(questions: restored.games[0].questions, goal: 1).tracked, 0)
        XCTAssertFalse(restored.games[0].isAdaptive)
    }
}
