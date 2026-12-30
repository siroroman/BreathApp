import XCTest

/// Smoke test and accessibility audit of the Exercises list (docs/agents/testing.md, UI tests).
@MainActor
final class ExercisesScreenUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testExercisesListShowsTheFourExercisesInOrderAndPassesAccessibilityAudit() throws {
        let app = launchApp()
        XCTAssertTrue(app.staticTexts["exercises.title"].waitForExistence(timeout: 5))
        let ids = ["box", "four-seven-eight", "coherent", "physiological-sigh"]
        let rows = ids.map { app.buttons["exercises.row.\($0)"] }
        for row in rows {
            XCTAssertTrue(row.exists)
        }
        let tops = rows.map(\.frame.minY)
        XCTAssertEqual(tops, tops.sorted(), "the rows are in the order of the list")
        try app.performAccessibilityAudit { isTabBarTextSize($0, in: app) }
    }

    func testRowIsReadAsOneElementWithItsPhases() {
        let app = launchApp()
        let row = app.buttons["exercises.row.box"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.label, "Box breathing, inhale 4 seconds, hold 4 seconds, exhale 4 seconds, hold 4 seconds")
        // XCUITest cannot read a hint: its text is checked in ExerciseTextTests.
    }

    func testAppStaysInPortrait() {
        let app = launchApp()
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }

        XCTAssertTrue(app.staticTexts["exercises.title"].waitForExistence(timeout: 5))
        let frame = app.windows.firstMatch.frame
        XCTAssertGreaterThan(frame.height, frame.width)
    }

    func testAtTheLargestTextSizeEveryRowIsReachableAndPassesAccessibilityAudit() throws {
        let app = launchApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")

        XCTAssertTrue(app.staticTexts["exercises.title"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit { isTabBarTextSize($0, in: app) }
        let last = app.buttons["exercises.row.physiological-sigh"]
        for _ in 0 ..< 4 where !last.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(last.isHittable, "the last row is reachable by scrolling")
        // Without contrast: after scrolling the audit reports it for rows that are off the screen. The colours of
        // the rows are checked by the audit at the top.
        try app.performAccessibilityAudit(for: XCUIAccessibilityAuditType.all.subtracting(.contrast)) {
            isTabBarTextSize($0, in: app)
        }
    }
}
