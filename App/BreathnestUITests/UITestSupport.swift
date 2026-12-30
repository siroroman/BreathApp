import XCTest

/// The language the app runs in. English is the default, so a test never reads text in the language of the
/// simulator.
enum UITestLanguage {
    case english
    case german
    /// English with every catalog string doubled: the longest text a translation is expected to have.
    case doubleLength

    var launchArguments: [String] {
        switch self {
        case .english: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        case .german: ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        case .doubleLength:
            ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-NSDoubleLocalizedStrings", "YES"]
        }
    }
}

/// Launches the app with empty saved data, optionally at a text size such as
/// UICTContentSizeCategoryAccessibilityXXXL.
@MainActor
func launchApp(
    contentSize: String? = nil, sessionSpeed: Int? = nil, language: UITestLanguage = .english
) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments += language.launchArguments + ["-ResetSavedData"]
    if let contentSize {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize]
    }
    if let sessionSpeed {
        app.launchArguments += ["-SessionSpeed", "\(sessionSpeed)"]
    }
    app.launch()
    return app
}

/// The Dynamic Type issue of the tab bar labels. They are `caption2`, drawn at 11 pt as in the design, which does not
/// shrink below the default text size, and the audit calls that partial support. They do grow with the text.
@MainActor
func isTabBarTextSize(_ issue: XCUIAccessibilityAuditIssue, in app: XCUIApplication) -> Bool {
    guard issue.auditType == .dynamicType, let element = issue.element, element.elementType == .button else {
        return false
    }
    return element.frame.minY >= app.buttons["tab.exercises"].frame.minY
}
