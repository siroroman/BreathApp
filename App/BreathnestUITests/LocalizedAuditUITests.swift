import XCTest

/// The accessibility audit of every screen in German and in the double-length pseudolanguage, at the largest text
/// size (#34). Elements are found by identifier, never by their text.
@MainActor
final class LocalizedAuditUITests: XCTestCase {
    private static let largest = "UICTContentSizeCategoryAccessibilityXXXL"

    override func setUp() async throws {
        continueAfterFailure = true
    }

    // One test for each group of screens: a failure or a sleeping Mac costs one group, not the whole run.

    func testGermanExercisesAndDetailPassTheAudit() throws {
        try auditExercisesAndDetail(in: .german)
    }

    func testGermanCustomExercisePassTheAudit() throws {
        try auditCustomExercise(in: .german)
    }

    func testGermanSettingsPassTheAudit() throws {
        try auditSettings(in: .german)
    }

    func testGermanStatsAndRemindersPassTheAudit() throws {
        try auditStatsAndReminders(in: .german)
    }

    func testGermanSessionPassTheAudit() throws {
        try auditSession(in: .german)
    }

    func testDoubleLengthExercisesAndDetailPassTheAudit() throws {
        try auditExercisesAndDetail(in: .doubleLength)
    }

    func testDoubleLengthCustomExercisePassTheAudit() throws {
        try auditCustomExercise(in: .doubleLength)
    }

    func testDoubleLengthSettingsPassTheAudit() throws {
        try auditSettings(in: .doubleLength)
    }

    func testDoubleLengthStatsAndRemindersPassTheAudit() throws {
        try auditStatsAndReminders(in: .doubleLength)
    }

    func testDoubleLengthSessionPassTheAudit() throws {
        try auditSession(in: .doubleLength)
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

    /// Audits the screen where it is, then scrolls it page by page and audits each page, until nothing moves.
    private func audit(_ app: XCUIApplication, _ screen: String, scrolls: Bool = true) throws {
        try auditPage(app, screen)
        guard scrolls else { return }
        var shown = try places(in: app.snapshot())
        for page in 2 ... 16 {
            // The audit may leave the screen back at its top: go down to where the last page stood.
            if try places(in: app.snapshot()) != shown {
                for _ in 2 ..< page {
                    drag(app)
                }
            }
            drag(app)
            let next = try places(in: app.snapshot())
            if next == shown { return }
            shown = next
            try auditPage(app, "\(screen)-\(page)")
        }
        XCTFail("\(screen) did not reach its end")
    }

    /// Dragged in the left margin: the time wheel and the text field keep a swipe over them to themselves.
    private func drag(_ app: XCUIApplication) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.75))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.3))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    /// Where everything stands. The page has stopped moving when this stays the same.
    private func places(in snapshot: XCUIElementSnapshot) -> [String] {
        ["\(snapshot.label) \(snapshot.frame.integral)"] + snapshot.children.flatMap { places(in: $0) }
    }

    private func auditPage(_ app: XCUIApplication, _ screen: String) throws {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = screen
        attachment.lifetime = .keepAlways
        add(attachment)
        let bottom = bottomEdge(of: app)
        // Without contrast: the colours do not depend on the language and the English audits check them. Here it
        // was reported for elements scrolled off the screen and for popover rows.
        try app.performAccessibilityAudit(for: XCUIAccessibilityAuditType.all.subtracting(.contrast)) { issue in
            let isKnown = Self.isKnown(issue, on: screen, above: bottom)
            if !isKnown {
                let element = issue.element?.debugDescription ?? "-"
                print("AUDIT \(screen): \(issue.auditType.rawValue) \(issue.compactDescription) \(element)")
            }
            return isKnown
        }
    }

    /// What the audit reports that is no fault of the screen. Everything else fails the test.
    private static func isKnown(_ issue: XCUIAccessibilityAuditIssue, on screen: String,
                                above bottom: CGFloat) -> Bool
    {
        guard let element = issue.element else {
            // The system time wheel draws a fixed font (as in `RemindersUITests`), and the end screen and the list
            // of sounds scroll the words that do not fit.
            return (screen.contains("Reminder") && issue.auditType == .dynamicType)
                || (["sessionDone", "sessionSounds"].contains { screen.hasPrefix($0) }
                    && issue.auditType == .textClipped)
        }
        // The tab bar labels: `caption2` does not shrink below the default size, which the audit calls partial
        // support. English raises it too (as in `RemindersUITests`).
        if issue.auditType == .dynamicType, element.elementType == .button, element.frame.minY >= bottom {
            return true
        }
        // The count in the torus has one size, set by the drawing (design screen 3). Not a text of a language.
        if issue.auditType == .dynamicType, element.identifier == "session.digit" { return true }
        // German paragraphs that hyphenate are reported as clipped although every line is drawn, also with a fixed
        // vertical size. Only these three; see the attached screenshots.
        let hyphenated = ["detail.pattern", "detail.description"].contains(element.identifier)
            || element.label.hasPrefix("Ein sanfter Anstoß")
        if issue.auditType == .textClipped, hyphenated { return true }
        // The Reminder segment is read through the system segmented control, which clips its own label (as in
        // `RemindersUITests`). The drawn segment wraps.
        return issue.auditType == .textClipped && ["Erinnerung", "Reminder Reminder"].contains(element.label)
    }

    private func wait(for element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element)")
    }

    private func auditExercisesAndDetail(in language: UITestLanguage) throws {
        var app = launch(language)
        wait(for: app.staticTexts["exercises.title"])
        try audit(app, "exercises")

        app = launch(language)
        tap(app.buttons["exercises.row.four-seven-eight"], in: app)
        wait(for: app.staticTexts["detail.title"])
        try audit(app, "detail")

        app = launch(language)
        tap(app.buttons["exercises.row.box"], in: app)
        tap(app.buttons["detail.durationValue"], in: app)
        wait(for: app.pickerWheels.firstMatch)
        try audit(app, "durationPicker", scrolls: false)

        app = launch(language)
        tap(app.buttons["exercises.row.box"], in: app)
        // The list opens below its row. Lower on the screen there is room for one row only, in English too.
        let soundsRow = app.buttons["detail.soundsRow"]
        for _ in 0 ..< 8 where !soundsRow.isHittable || soundsRow.frame.midY > app.frame.height / 3 {
            app.swipeUp(velocity: .slow)
        }
        tap(soundsRow, in: app)
        wait(for: app.buttons["sounds.option.chime"])
        try audit(app, "sounds", scrolls: false)
    }

    private func auditCustomExercise(in language: UITestLanguage) throws {
        let app = launch(language)
        tap(app.buttons["exercises.customRow"], in: app)
        wait(for: app.staticTexts["newExercise.title"])
        try audit(app, "newExercise")

        // Saved, then opened for editing.
        for _ in 0 ..< 8 where !app.textFields["newExercise.nameField"].isHittable {
            app.swipeDown()
        }
        let name = app.descendants(matching: .any)["newExercise.nameField"]
        tap(name, in: app)
        name.typeText("Abend\n")
        tap(app.buttons["newExercise.addButton"], in: app)
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Abend'")).firstMatch
        tap(row, in: app)
        tap(app.buttons["detail.editButton"], in: app)
        wait(for: app.staticTexts["newExercise.title"])
        try audit(app, "editExercise")
    }

    private func auditSettings(in language: UITestLanguage) throws {
        let app = launch(language)
        tap(app.buttons["exercises.settingsButton"], in: app)
        wait(for: app.staticTexts["settings.title"])
        try audit(app, "settings", scrolls: false)
        tap(app.buttons["settings.appearanceRow"], in: app)
        wait(for: app.staticTexts["settings.appearanceTitle"])
        try audit(app, "appearance", scrolls: false)
    }

    private func auditStatsAndReminders(in language: UITestLanguage) throws {
        var app = launch(language)
        tap(app.buttons["tab.stats"], in: app)
        wait(for: app.staticTexts["stats.total"])
        try audit(app, "stats")

        app = launch(language)
        tap(app.buttons["tab.stats"], in: app)
        app.segmentedControls.firstMatch.buttons.element(boundBy: 1).tap()
        wait(for: app.buttons["reminders.addRow"])
        try audit(app, "reminders")

        tap(app.buttons["reminders.addRow"], in: app)
        wait(for: app.staticTexts["newReminder.title"])
        try audit(app, "newReminder")

        tap(app.buttons["newReminder.addButton"], in: app)
        // The first Reminder asks for the notification permission, in the language of the simulator: the second
        // button allows.
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 5) { alert.buttons.element(boundBy: 1).tap() }
        let edit = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'reminders.edit.'")).firstMatch
        tap(edit, in: app)
        wait(for: app.staticTexts["newReminder.title"])
        try audit(app, "editReminder")
    }

    private func auditSession(in language: UITestLanguage) throws {
        var app = launch(language)
        tap(app.buttons["exercises.row.box"], in: app)
        tap(app.buttons["detail.startButton"], in: app)
        wait(for: app.buttons["session.stopButton"])
        // Paused: while the torus moves, the audit does not finish in time.
        app.buttons["session.pauseButton"].tap()
        try audit(app, "session", scrolls: false)
        tap(app.buttons["session.gearButton"], in: app)
        wait(for: app.buttons["session.menu.soundsRow"])
        try audit(app, "sessionMenu", scrolls: false)
        tap(app.buttons["session.menu.soundsRow"], in: app)
        wait(for: app.buttons["sounds.option.chime"])
        try audit(app, "sessionSounds", scrolls: false)

        app = launch(language, sessionSpeed: 20)
        tap(app.buttons["exercises.row.box"], in: app)
        // Sound off: starting a cue on the simulator's audio can block the app for minutes.
        let sound = app.switches["detail.soundToggle"]
        tap(sound, in: app)
        if sound.value as? String == "1" { sound.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap() }
        XCTAssertEqual(sound.value as? String, "0")
        tap(app.buttons["detail.startButton"], in: app)
        XCTAssertTrue(app.buttons["session.doneButton"].waitForExistence(timeout: 60))
        try audit(app, "sessionDone")
    }
}
