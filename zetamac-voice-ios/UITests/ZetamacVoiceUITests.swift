import XCTest

final class ZetamacVoiceUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(singleQuestion: Bool = true, duration: Int = 60, reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-system-keypad"]
        if reset { app.launchArguments += ["-reset-preferences", "-reset-history"] }
        if singleQuestion { app.launchArguments += ["-single-question", "-test-duration", String(duration)] }
        app.launch()
        return app
    }
    private func expectLabel(_ element: XCUIElement, _ value: String, timeout: TimeInterval = 5) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", value), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: timeout), .completed)
    }
    private func screenshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    private func enterAnswer(_ app: XCUIApplication) {
        let field = app.textFields["answerField"]
        field.tap()
        field.typeText("2")
    }

    func testAnswerStreakSurvivesRelaunchAndBreaksOnWrongAnswer() {
        let app = launch()
        app.buttons["startButton"].tap()
        let field = app.textFields["answerField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("2")
        field.typeText("2")
        expectLabel(app.staticTexts["answerStreakValue"], "Streak 2")
        app.buttons["pauseButton"].tap()
        app.buttons["End session"].tap()
        XCTAssertTrue(app.staticTexts["sessionComplete"].waitForExistence(timeout: 5))
        app.terminate()

        let relaunched = launch(reset: false)
        relaunched.buttons["startButton"].tap()
        expectLabel(relaunched.staticTexts["answerStreakValue"], "Streak 2")
        let resumedField = relaunched.textFields["answerField"]
        resumedField.typeText("3")
        expectLabel(relaunched.staticTexts["answerStreakValue"], "Streak 0")
        resumedField.typeText(XCUIKeyboardKey.delete.rawValue + "2")
        expectLabel(relaunched.staticTexts["scoreValue"], "1")
        expectLabel(relaunched.staticTexts["answerStreakValue"], "Streak 0")
        resumedField.typeText("2")
        expectLabel(relaunched.staticTexts["answerStreakValue"], "Streak 1")
    }

    func testRapidKeypadEntryWithAnswerSoundsEnabled() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-reset-preferences", "-reset-history", "-single-question",
                               "-two-digit-question", "-test-duration", "60", "-test-answer-effects"]
        app.launch()
        app.buttons["startButton"].tap()
        let one = app.buttons["keypadDigit-1"]
        let two = app.buttons["keypadDigit-2"]
        XCTAssertTrue(one.waitForExistence(timeout: 7))
        one.tap()
        expectLabel(app.staticTexts["scoreValue"], "0")
        XCTAssertEqual(app.textFields["answerField"].value as? String, "1")
        app.buttons["keypadDigit-9"].tap()
        XCTAssertEqual(app.textFields["answerField"].value as? String, "19")
        app.buttons["keypadDelete"].tap()
        two.tap()
        for _ in 0..<3 { one.tap(); two.tap() }
        expectLabel(app.staticTexts["scoreValue"], "4")
        expectLabel(app.staticTexts["answerStreakValue"], "Streak 3")
    }

    func testAdaptiveOnlyStreakCanBeTurnedOffAndResumed() {
        let app = launch(duration: 600)
        func chooseMode(_ mode: String, in target: XCUIApplication) {
            let option = target.segmentedControls["streakModePicker"].buttons[mode]
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            option.tap()
            XCTAssertTrue(option.isSelected)
            target.buttons["settingsDone"].tap()
        }
        func endRound() {
            app.buttons["End session"].tap()
            XCTAssertTrue(app.staticTexts["sessionComplete"].waitForExistence(timeout: 5))
            app.buttons["Back to setup"].tap()
        }
        app.buttons["openSettingsButton"].tap()
        XCTAssertTrue(app.segmentedControls["streakModePicker"].buttons["Both"].isSelected)
        chooseMode("Adaptive", in: app)

        app.buttons["startButton"].tap()
        enterAnswer(app)
        expectLabel(app.staticTexts["scoreValue"], "1")
        XCTAssertFalse(app.staticTexts["answerStreakValue"].exists)
        app.buttons["pauseButton"].tap()
        endRound()
        app.terminate()

        let restarted = launch(duration: 600, reset: false)
        restarted.tabBars.buttons["Adaptive"].tap()
        let start = restarted.buttons["startAdaptiveButton"]
        for _ in 0..<3 where !start.isHittable { restarted.swipeUp() }
        start.tap()
        let streak = restarted.staticTexts["answerStreakValue"]
        expectLabel(streak, "Streak 0")
        enterAnswer(restarted)
        expectLabel(streak, "Streak 1")
        restarted.buttons["pauseButton"].tap()
        restarted.buttons["Voice & appearance"].tap()
        chooseMode("Off", in: restarted)
        restarted.buttons["resumeButton"].tap()
        enterAnswer(restarted)
        expectLabel(restarted.staticTexts["scoreValue"], "2")
        XCTAssertFalse(streak.exists)
        restarted.buttons["pauseButton"].tap()
        restarted.buttons["Voice & appearance"].tap()
        chooseMode("Both", in: restarted)
        restarted.buttons["resumeButton"].tap()
        expectLabel(streak, "Streak 1")
    }
    func testAdaptiveFocusQuestionCanBeAddedAndDrilledOnItsOwn() {
        let app = launch(duration: 60)
        app.tabBars.buttons["Adaptive"].tap()
        let order = app.segmentedControls["adaptiveQuestionOrder"]
        XCTAssertTrue(order.buttons["Shuffle"].isSelected)
        order.buttons["In Order"].tap()
        XCTAssertTrue(order.buttons["In Order"].isSelected)
        let focus = app.buttons["focusLibrary"]
        XCTAssertTrue(focus.waitForExistence(timeout: 5))
        focus.tap()
        func save(_ first: String, _ second: String) {
            app.buttons["addFocusQuestion"].tap()
            let left = app.textFields["focusLeft"]
            XCTAssertTrue(left.waitForExistence(timeout: 5))
            left.tap()
            left.typeText(first)
            let right = app.textFields["focusRight"]
            right.tap()
            right.typeText(second)
            app.buttons["saveFocusQuestion"].tap()
        }
        save("7", "8")
        save("3", "4")
        XCTAssertTrue(app.staticTexts["7 + 8"].waitForExistence(timeout: 5))
        let excluded = app.buttons["Include 3 plus 4 in drill"]
        XCTAssertTrue(excluded.waitForExistence(timeout: 5))
        excluded.tap()
        XCTAssertEqual(excluded.value as? String, "Excluded")
        XCTAssertTrue(app.staticTexts["3 + 4"].exists)
        app.navigationBars.buttons["Adaptive"].tap()
        app.segmentedControls["adaptiveScope"].buttons["Selected only"].tap()
        let start = app.buttons["startAdaptiveButton"]
        for _ in 0..<3 where !start.isHittable { app.swipeUp() }
        start.tap()
        expectLabel(app.staticTexts["question"], "7 plus 8")
        app.textFields["answerField"].typeText("15")
        expectLabel(app.staticTexts["scoreValue"], "1")
        expectLabel(app.staticTexts["question"], "7 plus 8")
    }

    func testExactAdaptiveDurationCanExceedOneHour() {
        let app = launch()
        app.tabBars.buttons["Adaptive"].tap()
        app.buttons["roundDurationButton"].tap()
        app.segmentedControls["durationControlStyle"].buttons["Exact"].tap()
        let duration = app.textFields["durationField"]
        XCTAssertTrue(duration.waitForExistence(timeout: 5))
        duration.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        if !app.keyboards.firstMatch.waitForExistence(timeout: 3) { duration.tap() }
        duration.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2) + "3750")
        app.buttons["saveRoundDuration"].tap()
        let start = app.buttons["startAdaptiveButton"]
        for _ in 0..<3 where !start.isHittable { app.swipeUp() }
        start.tap()
        XCTAssertTrue(app.staticTexts["countdown"].label.hasPrefix("Time remaining 1:0"))
    }

    func testAdaptivePracticeSavesSkippedFactsAndKeepsClassicAvailable() {
        let app = launch(duration: 600)
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Adaptive"].tap()
        let start = app.buttons["startAdaptiveButton"]
        for _ in 0..<3 where !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.isHittable)
        screenshot(app, "Adaptive-setup")
        start.tap()
        let skip = app.buttons["skipAdaptiveQuestion"]
        XCTAssertTrue(skip.waitForExistence(timeout: 8))
        skip.tap()
        expectLabel(app.staticTexts["scoreValue"], "0")
        enterAnswer(app)
        expectLabel(app.staticTexts["scoreValue"], "1")
        app.buttons["pauseButton"].tap()
        app.buttons["End session"].tap()
        XCTAssertTrue(app.staticTexts["sessionComplete"].waitForExistence(timeout: 5))
        app.buttons["Back to setup"].tap()
        XCTAssertTrue(app.buttons["startAdaptiveButton"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(app.staticTexts["Speed breakdown"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Practice"].tap()
        XCTAssertTrue(app.buttons["startButton"].waitForExistence(timeout: 5))
    }
    func testBundledVoicePlaysAndSelectionIsSaved() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-test-natural-voice", "-reset-preferences"]
        app.launch()
        func openVoicePicker() {
            app.buttons["openSettingsButton"].tap()
            let link = app.buttons["voiceSettingsLink"]
            for _ in 0..<4 where !link.isHittable { app.swipeUp() }
            link.tap()
            XCTAssertTrue(app.navigationBars["Voice"].waitForExistence(timeout: 5))
        }
        openVoicePicker()
        XCTAssertEqual(app.buttons["naturalVoice-0"].value as? String, "Selected")
        app.buttons["Preview Natural 2"].tap()
        expectLabel(app.staticTexts["naturalPlaybackCount"], "Natural voice playbacks: 1", timeout: 30)
        app.buttons["naturalVoice-3"].tap()
        XCTAssertEqual(app.buttons["naturalVoice-3"].value as? String, "Selected")
        screenshot(app, "Natural-voice-picker")
        app.terminate()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        openVoicePicker()
        XCTAssertEqual(app.buttons["naturalVoice-3"].value as? String, "Selected")
    }

    func testMarinPreviewUsesTheSelectedSpeakingSpeed() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-test-natural-voice", "-reset-preferences"]
        app.launch()
        app.buttons["openSettingsButton"].tap()
        let voiceLink = app.buttons["voiceSettingsLink"]
        for _ in 0..<4 where !voiceLink.isHittable { app.swipeUp() }
        voiceLink.tap()
        let marin = app.buttons["naturalVoice-100"]
        XCTAssertTrue(marin.waitForExistence(timeout: 5))
        marin.tap()
        app.navigationBars["Voice"].buttons.firstMatch.tap()

        let speed = app.sliders["speechRateSlider"]
        for _ in 0..<4 where !speed.isHittable { app.swipeUp() }
        let displayedRate = app.staticTexts["clipSpeedValue"]
        let appliedRate = app.staticTexts["naturalPlaybackRate"]
        let tryVoice = app.buttons["Try voice"]
        for _ in 0..<4 where !tryVoice.isHittable { app.swipeUp() }
        XCTAssertTrue(speed.isHittable)
        speed.adjust(toNormalizedSliderPosition: 1)
        let fast = displayedRate.label.replacingOccurrences(of: "×", with: "")
        XCTAssertGreaterThan(Double(fast) ?? 0, 1.20, "Expected faster playback, got \(fast)")
        tryVoice.tap()
        expectLabel(appliedRate, fast, timeout: 15)

        speed.adjust(toNormalizedSliderPosition: 0)
        let slow = displayedRate.label.replacingOccurrences(of: "×", with: "")
        let slowRate = Double(slow) ?? 0
        XCTAssertTrue((0.65...0.95).contains(slowRate), "Expected slow playback, got \(slow)")
        tryVoice.tap()
        expectLabel(appliedRate, slow, timeout: 15)
    }

    func testHomeScreenIconPickerShowsFiveChoices() {
        let app = launch(singleQuestion: false)
        app.buttons["openSettingsButton"].tap()
        let link = app.buttons["appIconSettingsLink"]
        for _ in 0..<6 where !link.isHittable { app.swipeUp() }
        link.tap()
        XCTAssertTrue(app.navigationBars["App Icon"].waitForExistence(timeout: 5))
        for name in ["jade", "ocean", "violet", "sunset", "midnight"] {
            XCTAssertTrue(app.buttons["appIcon-\(name)"].exists)
        }
        screenshot(app, "App-icon-picker")
    }

    func testOpenAITextToSpeechPlaysAudioFromServer() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-test-openai-tts", "-reset-preferences"]
        app.launch()
        app.buttons["openSettingsButton"].tap()
        let link = app.buttons["openAITTSLink"]
        for _ in 0..<4 where !link.isHittable { app.swipeUp() }
        link.tap()
        XCTAssertTrue(app.navigationBars["OpenAI Text to Speech"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textViews["openAITTSInput"].value as? String, "Two plus nine.")
        XCTAssertTrue(app.buttons["openAITTSVoice"].exists)
        XCTAssertTrue(app.buttons["openAITTSVibe"].exists)
        let generate = app.buttons["openAITTSGenerate"]
        if !generate.isHittable { app.swipeUp() }
        generate.tap()
        let playback = app.buttons["openAITTSPlayback"]
        guard playback.waitForExistence(timeout: 12) else {
            let error = app.staticTexts["openAITTSError"]
            XCTFail(error.exists ? error.label : "No playback controls appeared after generating audio.")
            return
        }
        expectLabel(playback, "Stop", timeout: 4)
        XCTAssertTrue(app.buttons["openAITTSSave"].exists)
        screenshot(app, "OpenAI-text-to-speech")
    }

    func testOpenAIVoiceReadsPracticeQuestions() {
        let app = XCUIApplication()
        let arguments = ["-ui-testing", "-test-openai-tts", "-system-keypad", "-single-question"]
        app.launchArguments = arguments + ["-reset-preferences", "-reset-history"]
        app.launch()
        app.buttons["openSettingsButton"].tap()
        app.buttons["voiceSettingsLink"].tap()
        let voiceMenu = app.buttons["practiceOpenAIVoice"]
        if !voiceMenu.isHittable { app.swipeUp() }
        voiceMenu.tap()
        let marin = app.buttons["Marin"]
        XCTAssertTrue(marin.waitForExistence(timeout: 5))
        marin.tap()
        XCTAssertTrue(app.buttons["Preview Marin"].waitForExistence(timeout: 5))
        screenshot(app, "OpenAI-practice-voice")

        app.terminate()
        app.launchArguments = arguments
        app.launch()
        app.buttons["startButton"].tap()
        let playbacks = app.staticTexts["openAIPlaybackCount"]
        expectLabel(playbacks, "OpenAI playbacks: 1", timeout: 10)
        enterAnswer(app)
        expectLabel(app.staticTexts["scoreValue"], "1")
        expectLabel(playbacks, "OpenAI playbacks: 2", timeout: 10)
        app.buttons["repeatButton"].tap()
        expectLabel(playbacks, "OpenAI playbacks: 3", timeout: 10)
    }

    func testQuestionFlowShowsTheExactNextQuestion() throws {
        let app = launch(singleQuestion: false)
        app.buttons["startButton"].tap()
        let current = app.staticTexts["question"]
        let next = app.staticTexts["nextQuestion"]
        XCTAssertTrue(current.waitForExistence(timeout: 5))
        XCTAssertTrue(next.exists)
        let preview = next.label
        XCTAssertTrue(preview.hasPrefix("Next: "))
        screenshot(app, "Question-flow-top-to-bottom")

        let words = current.label.split(separator: " ")
        let left = try XCTUnwrap(words.first.flatMap { Int($0) })
        let right = try XCTUnwrap(words.last.flatMap { Int($0) })
        let answer: Int
        switch words.dropFirst().dropLast().joined(separator: " ") {
        case "plus": answer = left + right
        case "minus": answer = left - right
        case "times": answer = left * right
        case "divided by": answer = left / right
        default: XCTFail("Unexpected question: \(current.label)"); return
        }
        let field = app.textFields["answerField"]
        field.tap()
        field.typeText(String(answer))
        expectLabel(app.staticTexts["scoreValue"], "1")
        expectLabel(current, String(preview.dropFirst("Next: ".count)))
        XCTAssertTrue(app.keyboards.firstMatch.exists)
    }

    func testThemeCustomizationIsSavedAndCanBeReset() {
        let app = launch(singleQuestion: false)
        func openThemes() {
            app.buttons["openSettingsButton"].tap()
            let link = app.buttons["themeSettingsLink"]
            for _ in 0..<5 where !link.isHittable { app.swipeUp() }
            link.tap()
            XCTAssertTrue(app.navigationBars["Themes"].waitForExistence(timeout: 5))
        }
        openThemes()
        let ocean = app.buttons["themePreset-ocean"]
        ocean.tap()
        XCTAssertEqual(ocean.value as? String, "Selected")
        let strength = app.sliders["themeBackgroundStrength"]
        if !strength.isHittable { app.swipeUp() }
        let defaultStrength = strength.value as? String
        strength.adjust(toNormalizedSliderPosition: 0.85)
        let customStrength = strength.value as? String
        XCTAssertNotEqual(customStrength, defaultStrength)
        screenshot(app, "Themes-ocean")
        app.terminate()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        openThemes()
        XCTAssertEqual(ocean.value as? String, "Selected")
        if !strength.isHittable { app.swipeUp() }
        XCTAssertEqual(strength.value as? String, customStrength)
        let reset = app.buttons["Reset this theme"]
        if !reset.isHittable { app.swipeUp() }
        reset.tap()
        XCTAssertEqual(strength.value as? String, defaultStrength)
    }
    func testAutomaticSpeechAdvanceRepeatAndPersistentKeyboard() throws {
        let app = launch(duration: 600)
        screenshot(app, "Setup")
        app.buttons["startButton"].tap()
        let field = app.textFields["answerField"]
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        expectLabel(app.staticTexts["speechRequestCount"], "Speech requests: 1")
        XCTAssertEqual(app.staticTexts["question"].label, "1 plus 1")
        screenshot(app, "Practice-light")
        enterAnswer(app)
        expectLabel(app.staticTexts["scoreValue"], "1")
        expectLabel(app.staticTexts["speechRequestCount"], "Speech requests: 2")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        XCTAssertTrue(["", "Answer"].contains(field.value as? String ?? ""))
        app.buttons["repeatButton"].tap()
        expectLabel(app.staticTexts["speechRequestCount"], "Speech requests: 3")
        app.buttons["autoSpeechButton"].tap()
        enterAnswer(app)
        expectLabel(app.staticTexts["scoreValue"], "2")
        XCTAssertEqual(app.staticTexts["speechRequestCount"].label, "Speech requests: 3")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        app.buttons["autoSpeechButton"].tap()
        expectLabel(app.staticTexts["speechRequestCount"], "Speech requests: 4")
    }
    func testPauseResumeAndGameExpiration() throws {
        let app = launch(duration: 30)
        app.buttons["startButton"].tap()
        XCTAssertTrue(app.textFields["answerField"].waitForExistence(timeout: 8))
        app.buttons["pauseButton"].tap()
        let paused = app.staticTexts["pausedCountdown"]
        XCTAssertTrue(paused.waitForExistence(timeout: 3))
        let remaining = paused.label
        let delay = expectation(description: "Paused clock remains fixed")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { delay.fulfill() }
        wait(for: [delay], timeout: 3)
        XCTAssertEqual(paused.label, remaining)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        screenshot(app, "Paused")
        app.buttons["resumeButton"].tap()
        XCTAssertTrue(app.staticTexts["sessionComplete"].waitForExistence(timeout: 40))
        XCTAssertEqual(app.staticTexts["finalScore"].label, "0")
        screenshot(app, "Results")
    }
    func testPreferencesSurviveRelaunchAndDarkAppearance() throws {
        let app = launch(singleQuestion: false)
        app.buttons["openSettingsButton"].tap()
        let toggle = app.switches["settingsAutoSpeech"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 4))
        // Target the switch itself rather than the center of its full Form row.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let switchedOff = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [switchedOff], timeout: 5), .completed)
        let dark = app.segmentedControls["appearancePicker"].buttons["Dark"]
        for _ in 0..<6 where !dark.isHittable { app.swipeUp() }
        dark.tap()
        screenshot(app, "Settings-dark")
        app.buttons["settingsDone"].tap()
        app.terminate()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.buttons["openSettingsButton"].tap()
        XCTAssertTrue(app.switches["settingsAutoSpeech"].waitForExistence(timeout: 4))
        XCTAssertEqual(app.switches["settingsAutoSpeech"].value as? String, "0")
        let selectedDark = app.segmentedControls["appearancePicker"].buttons["Dark"]
        for _ in 0..<6 where !selectedDark.isHittable { app.swipeUp() }
        XCTAssertTrue(selectedDark.isSelected)
    }
    func testSavedHistorySurvivesRelaunchAndRecordCelebratesOnlyOnce() throws {
        let app = launch(duration: 600)
        app.buttons["startButton"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        enterAnswer(app)
        expectLabel(app.staticTexts["scoreValue"], "1")
        app.buttons["pauseButton"].tap()
        app.buttons["End session"].tap()
        XCTAssertTrue(app.staticTexts["sessionComplete"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["savedSessionButton"].exists)
        app.terminate()
        app.launchArguments = ["-ui-testing", "-single-question", "-test-duration", "600"]
        app.launch()
        app.tabBars.buttons["History"].tap()
        let savedGame = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "historyGame-")).firstMatch
        XCTAssertTrue(savedGame.waitForExistence(timeout: 5))
        screenshot(app, "History-saved")
        savedGame.tap()
        XCTAssertTrue(app.navigationBars["Session details"].waitForExistence(timeout: 5))
        let solved = app.staticTexts["solvedQuestion-0"]
        for _ in 0..<4 where !solved.isHittable { app.swipeUp() }
        XCTAssertTrue(solved.waitForExistence(timeout: 5))
        XCTAssertEqual(solved.label, "1 + 1 = 2")
        screenshot(app, "Session-details")
        let replay = app.buttons["Practice these settings"]
        for _ in 0..<3 where !replay.isHittable { app.swipeDown() }
        replay.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        enterAnswer(app)
        expectLabel(app.staticTexts["scoreValue"], "1")
        XCTAssertFalse(app.staticTexts["newRecordBadge"].exists)
        enterAnswer(app)
        expectLabel(app.staticTexts["scoreValue"], "2")
        XCTAssertTrue(app.staticTexts["newRecordBadge"].exists)
        expectLabel(app.staticTexts["recordCelebrationCount"], "Record celebrations: 1")
        enterAnswer(app)
        expectLabel(app.staticTexts["scoreValue"], "3")
        expectLabel(app.staticTexts["recordCelebrationCount"], "Record celebrations: 1")
        screenshot(app, "New-personal-best")
        app.buttons["pauseButton"].tap()
        app.buttons["End session"].tap()
        app.buttons["Back to setup"].tap()
        app.tabBars.buttons["Progress"].tap()
        screenshot(app, "Progress")
    }
    func testCustomKeypadPreviewUsesBothLayouts() {
        let app = launch()
        app.buttons["openSettingsButton"].tap()
        app.buttons["customizeKeypad"].tap()
        let picker = app.segmentedControls["keypadEditorStyle"]
        let preview = app.staticTexts["keypadPreviewDimensions"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        picker.buttons["iOS-style"].tap()
        let original = preview.label
        let width = app.sliders["keypadSlider-keyWidth"]
        XCTAssertTrue(width.isHittable)
        width.adjust(toNormalizedSliderPosition: 0.15)
        let adjusted = preview.label
        XCTAssertNotEqual(adjusted, original)
        picker.buttons["Raised circles"].tap()
        XCTAssertNotEqual(preview.label, adjusted)
        picker.buttons["iOS-style"].tap()
        XCTAssertEqual(preview.label, adjusted)
        app.buttons["keypadDigit-2"].tap()
        expectLabel(app.staticTexts["keypadSample"], "2")
        screenshot(app, "Custom-keypad-live-preview")
    }

    func testRaisedCircularKeypadFastAnswersDeletionAndSavedHeight() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-reset-preferences", "-reset-history", "-single-question", "-two-digit-question", "-test-duration", "600"]
        app.launch()
        app.buttons["startButton"].tap()
        screenshot(app, "Raised-keypad-initial")
        let one = app.buttons["keypadDigit-1"]
        XCTAssertTrue(one.waitForExistence(timeout: 8))
        let two = app.buttons["keypadDigit-2"]
        let zero = app.buttons["keypadDigit-0"]
        let originalY = one.frame.minY
        XCTAssertGreaterThanOrEqual(one.frame.width, 70)
        XCTAssertGreaterThanOrEqual(one.frame.height, 70)
        XCTAssertLessThan(one.frame.midY, app.frame.height * 0.5)
        XCTAssertLessThan(zero.frame.maxY, app.frame.height * 0.85)
        XCTAssertEqual(two.frame.midX, zero.frame.midX, accuracy: 1)
        screenshot(app, "Raised-keypad-light")
        one.tap()
        XCTAssertEqual(app.textFields["answerField"].value as? String, "1")
        app.buttons["keypadDigit-9"].tap()
        XCTAssertEqual(app.textFields["answerField"].value as? String, "19")
        XCTAssertEqual(app.staticTexts["scoreValue"].label, "0")
        app.buttons["keypadDelete"].tap()
        XCTAssertEqual(app.textFields["answerField"].value as? String, "1")
        two.tap()
        expectLabel(app.staticTexts["scoreValue"], "1")
        expectLabel(app.staticTexts["speechRequestCount"], "Speech requests: 2")
        XCTAssertTrue(one.isHittable)
        one.tap(); two.tap()
        expectLabel(app.staticTexts["scoreValue"], "2")
        XCTAssertTrue(["", "Answer"].contains(app.textFields["answerField"].value as? String ?? ""))
        app.buttons["pauseButton"].tap()
        app.buttons["Voice & appearance"].tap()
        let height = app.sliders["keypadHeightSlider"]
        XCTAssertTrue(height.waitForExistence(timeout: 5))
        height.adjust(toNormalizedSliderPosition: 0.1)
        let savedHeight = height.value as? String
        let dark = app.segmentedControls["appearancePicker"].buttons["Dark"]
        for _ in 0..<6 where !dark.isHittable { app.swipeUp() }
        dark.tap()
        app.buttons["settingsDone"].tap()
        app.buttons["resumeButton"].tap()
        XCTAssertTrue(one.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(one.frame.minY, originalY + 30)
        let loweredY = one.frame.minY
        screenshot(app, "Raised-keypad-lower-dark")
        app.terminate()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.buttons["openSettingsButton"].tap()
        XCTAssertTrue(app.segmentedControls["keypadStylePicker"].buttons["Raised circles"].isSelected)
        XCTAssertEqual(app.sliders["keypadHeightSlider"].value as? String, savedHeight)
        app.buttons["settingsDone"].tap()
        app.buttons["startButton"].tap()
        XCTAssertTrue(one.waitForExistence(timeout: 5))
        XCTAssertEqual(one.frame.minY, loweredY, accuracy: 3)
        one.tap(); two.tap()
        expectLabel(app.staticTexts["scoreValue"], "1")
    }
}
