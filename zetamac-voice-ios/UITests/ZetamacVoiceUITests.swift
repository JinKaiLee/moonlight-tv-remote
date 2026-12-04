import XCTest

final class ZetamacVoiceUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(singleQuestion: Bool = true, duration: Int = 60, reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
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
        for _ in 0..<3 where !dark.isHittable { app.swipeUp() }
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
        for _ in 0..<3 where !selectedDark.isHittable { app.swipeUp() }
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
}
