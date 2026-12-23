import XCTest

/// Smoke test of a whole Session on the shortest Exercise (docs/agents/testing.md, UI tests). The DEBUG launch
/// argument speeds the Session up, so Lead-in, breathing and the end screen take seconds.
@MainActor
final class SessionUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testWholeSessionRunsFromStartToDone() {
        let app = launchApp(sessionSpeed: 20)
        app.buttons["exercises.row.box"].tap()
        let duration = app.buttons["detail.durationValue"]
        XCTAssertTrue(duration.waitForExistence(timeout: 5))
        duration.tap()
        app.pickerWheels.firstMatch.adjust(toPickerWheelValue: "1 min")
        app.buttons["detail.startButton"].tap()

        XCTAssertTrue(app.buttons["session.pauseButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["session.stopButton"].exists)

        let done = app.buttons["session.doneButton"]
        XCTAssertTrue(done.waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts["session.completeTitle"].label, "Session complete")
        XCTAssertEqual(app.staticTexts["session.summary"].label, "Box breathing · 4 Cycles · 1:04")
        XCTAssertFalse(app.buttons["session.pauseButton"].exists)
        done.tap()

        XCTAssertTrue(app.staticTexts["detail.title"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["detail.durationValue"].value as? String, "1 minute")
    }

    func testStopReturnsToTheSheetWithNoEndScreen() {
        let app = launchApp()
        app.buttons["exercises.row.box"].tap()
        app.buttons["detail.startButton"].tap()
        XCTAssertEqual(app.staticTexts["session.title"].label, "Get ready")
        app.buttons["session.stopButton"].tap()

        XCTAssertTrue(app.staticTexts["detail.title"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["session.completeTitle"].exists)
        XCTAssertEqual(app.buttons["detail.durationValue"].value as? String, "5 minutes")
    }

    func testGearOpensTheMenuAndAChangeIsSavedWithoutPausingTheSession() {
        let app = launchApp()
        app.buttons["exercises.row.box"].tap()
        app.buttons["detail.startButton"].tap()
        let gear = app.buttons["session.gearButton"]
        XCTAssertTrue(gear.waitForExistence(timeout: 5))
        XCTAssertEqual(gear.label, "Settings")
        gear.tap()

        let haptics = app.switches["session.menu.hapticsToggle"]
        XCTAssertTrue(haptics.waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["session.menu.soundToggle"].exists)
        let voice = app.switches["session.menu.voiceToggle"]
        XCTAssertEqual(voice.value as? String, "0")
        XCTAssertGreaterThan(voice.frame.midY, app.switches["session.menu.soundToggle"].frame.midY)
        XCTAssertLessThan(voice.frame.midY, haptics.frame.midY)
        XCTAssertEqual(app.buttons["session.menu.soundsRow"].value as? String, "Soft bell")
        haptics.switches.firstMatch.tap()

        // The Session keeps running behind the menu; a tap outside closes it and Pause is one tap away.
        XCTAssertEqual(app.buttons["session.pauseButton"].label, "Pause")
        app.otherElements["PopoverDismissRegion"].firstMatch.tap()
        XCTAssertFalse(haptics.exists)
        app.buttons["session.pauseButton"].tap()
        XCTAssertEqual(app.buttons["session.pauseButton"].label, "Resume")
        app.buttons["session.stopButton"].tap()

        XCTAssertTrue(app.switches["detail.hapticsToggle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["detail.hapticsToggle"].value as? String, "0")
    }

    func testSoundsListInTheMenuChangesTheChosenSound() {
        let app = launchApp()
        app.buttons["exercises.row.box"].tap()
        app.buttons["detail.startButton"].tap()
        app.buttons["session.gearButton"].tap()
        app.buttons["session.menu.soundsRow"].tap()
        app.buttons["sounds.option.chime"].tap()
        XCTAssertEqual(app.buttons["session.menu.soundsRow"].value as? String, "Chime")
    }

    func testGearIsNotOnTheEndScreen() {
        let app = launchApp(sessionSpeed: 20)
        app.buttons["exercises.row.box"].tap()
        app.buttons["detail.durationValue"].tap()
        app.pickerWheels.firstMatch.adjust(toPickerWheelValue: "1 min")
        // Sound off: starting a cue on the simulator's audio can block the app for minutes.
        let sound = app.switches["detail.soundToggle"]
        for _ in 0 ..< 4 where !sound.isHittable {
            app.swipeUp()
        }
        sound.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(sound.value as? String, "0")
        app.buttons["detail.startButton"].tap()
        XCTAssertTrue(app.buttons["session.gearButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["session.doneButton"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["session.gearButton"].exists)
    }
}
