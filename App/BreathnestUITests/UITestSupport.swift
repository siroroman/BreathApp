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
