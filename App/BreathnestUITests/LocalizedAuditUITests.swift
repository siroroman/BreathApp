import XCTest

/// The accessibility audit of every screen in German and in the double-length pseudolanguage, at the largest text
/// size (#34). Elements are found by identifier, never by their text.
@MainActor
final class LocalizedAuditUITests: XCTestCase {
    private static let largest = "UICTContentSizeCategoryAccessibilityXXXL"

    override func setUp() async throws {
        continueAfterFailure = true
    }

    func testGermanScreensPassTheAudit() throws {
        try auditEveryScreen(in: .german)
    }

    func testDoubleLengthScreensPassTheAudit() throws {
        try auditEveryScreen(in: .doubleLength)
    }

    private func auditEveryScreen(in language: UITestLanguage) throws {
        try auditExercisesAndSheets(in: language)
        try auditStatsAndReminders(in: language)
        try auditSession(in: language)
    }

    private func launch(_ language: UITestLanguage, sessionSpeed: Int? = nil) -> XCUIApplication {
        launchApp(contentSize: Self.largest, sessionSpeed: sessionSpeed, language: language)
    }

    /// Where the tab bar starts, or the bottom of the screen when a sheet or the Session covers it.
    private func bottomEdge(of app: XCUIApplication) -> CGFloat {
        let tab = app.buttons["tab.exercises"]
        return tab.exists && tab.isHittable ? tab.frame.minY : app.frame.maxY
    }

    /// Scrolls until the element is clear of the tab bar, then taps it.
    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element)")
        let isTab = element.identifier.hasPrefix("tab.")
        for _ in 0 ..< 8 where !element.isHittable || (!isTab && element.frame.midY > bottomEdge(of: app)) {
            app.swipeUp()
        }
        element.tap()
    }

    private func audit(_ app: XCUIApplication, _ screen: String) throws {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = screen
        attachment.lifetime = .keepAlways
        add(attachment)
        let bottom = bottomEdge(of: app)
        try app.performAccessibilityAudit { issue in
            let isKnown = Self.isKnown(issue, on: screen, above: bottom)
            if !isKnown {
                let element = issue.element?.debugDescription ?? "-"
                print("AUDIT \(screen): \(issue.auditType.rawValue) \(issue.compactDescription) \(element)")
            }
            return isKnown
        }
    }

    /// What the audit reports that is no fault of the screen. Everything else fails the test.
    private static func isKnown(_ issue: XCUIAccessibilityAuditIssue, on screen: String, above bottom: CGFloat) -> Bool {
        guard let element = issue.element else {
            // The system time wheel draws a fixed font (as in `RemindersUITests`), and the end screen scrolls the
            // words that do not fit above Done.
            return (screen == "newReminder" && issue.auditType == .dynamicType)
                || (screen == "sessionDone" && issue.auditType == .textClipped)
        }
        // The tab bar labels: `caption2` does not shrink below the default size, which the audit calls partial
        // support. English raises it too (as in `RemindersUITests`).
        if issue.auditType == .dynamicType, element.elementType == .button, element.frame.minY >= bottom {
            return true
        }
        // German paragraphs that hyphenate are reported as clipped although every line is drawn, also with a fixed
        // vertical size. Only these three; see the attached screenshots.
        let hyphenated = ["detail.pattern", "detail.description"].contains(element.identifier)
            || element.label.hasPrefix("Ein sanfter Anstoß")
        if issue.auditType == .textClipped, hyphenated { return true }
        // Content scrolled under the tab bar is measured against the bar over it.
        if issue.auditType == .contrast, element.frame.maxY > bottom { return true }
        // The Reminder segment is read through the system segmented control, which clips its own label (as in
        // `RemindersUITests`). The drawn segment wraps.
        return issue.auditType == .textClipped && ["Erinnerung", "Reminder Reminder"].contains(element.label)
    }

    private func auditExercisesAndSheets(in language: UITestLanguage) throws {
        var app = launch(language)
        XCTAssertTrue(app.staticTexts["exercises.title"].waitForExistence(timeout: 5))
        try audit(app, "exercises")

        tap(app.buttons["exercises.row.four-seven-eight"], in: app)
        XCTAssertTrue(app.staticTexts["detail.title"].waitForExistence(timeout: 5))
        try audit(app, "detail")

        app = launch(language)
        tap(app.buttons["exercises.customRow"], in: app)
        XCTAssertTrue(app.staticTexts["newExercise.title"].waitForExistence(timeout: 5))
        try audit(app, "newExercise")

        app = launch(language)
        tap(app.buttons["exercises.settingsButton"], in: app)
        XCTAssertTrue(app.staticTexts["settings.title"].waitForExistence(timeout: 5))
        try audit(app, "settings")
    }

    private func auditStatsAndReminders(in language: UITestLanguage) throws {
        let app = launch(language)
        tap(app.buttons["tab.stats"], in: app)
        XCTAssertTrue(app.staticTexts["stats.total"].waitForExistence(timeout: 5))
        try audit(app, "stats")

        app.segmentedControls.firstMatch.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons["reminders.addRow"].waitForExistence(timeout: 5))
        try audit(app, "reminders")

        tap(app.buttons["reminders.addRow"], in: app)
        XCTAssertTrue(app.staticTexts["newReminder.title"].waitForExistence(timeout: 5))
        try audit(app, "newReminder")
    }

    private func auditSession(in language: UITestLanguage) throws {
        let app = launch(language, sessionSpeed: 20)
        tap(app.buttons["exercises.row.box"], in: app)
        tap(app.buttons["detail.startButton"], in: app)
        XCTAssertTrue(app.buttons["session.stopButton"].waitForExistence(timeout: 5))
        try audit(app, "session")
        XCTAssertTrue(app.buttons["session.doneButton"].waitForExistence(timeout: 60))
        try audit(app, "sessionDone")
    }
}
