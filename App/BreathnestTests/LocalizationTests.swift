import Foundation
import Testing

@testable import Breathnest

/// The compiled String Catalog, read one language at a time. The test host runs in English, so another language
/// is read from its own `.lproj`.
@Suite struct LocalizationTests {
    @Test(arguments: [
        ("en", ["1 Cycle", "2 Cycles", "5 Cycles"]),
        ("cs", ["1 cyklus", "2 cykly", "5 cyklů"]),
        ("sk", ["1 cyklus", "2 cykly", "5 cyklov"]),
        ("de", ["1 Zyklus", "2 Zyklen", "5 Zyklen"]),
        ("fr", ["1 cycle", "2 cycles", "5 cycles"]),
        ("es", ["1 ciclo", "2 ciclos", "5 ciclos"]),
    ])
    func sessionSummaryCountsCyclesInTheFormOfTheLanguage(language: String, expected: [String]) throws {
        let format = try string("session.summary %@ %lld %@", in: language)
        let summaries = [1, 2, 5].map { count in
            String(format: format, locale: Locale(identifier: language), "Box", count, "5:04")
        }
        #expect(summaries == expected.map { "Box · \($0) · 5:04" })
    }

    @Test(arguments: [("cs", "Nádech"), ("sk", "Nádych"), ("de", "Einatmen"), ("fr", "Inspirer"), ("es", "Inhalar")])
    func phaseNamesFollowTheTermTable(language: String, inhale: String) throws {
        let shown = try string("phase.inhale", in: language)
        #expect(shown == inhale)
    }

    private func string(_ key: String, in language: String) throws -> String {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        return bundle.localizedString(forKey: key, value: nil, table: nil)
    }
}
