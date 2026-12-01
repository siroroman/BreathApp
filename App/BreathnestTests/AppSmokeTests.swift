import BreathnestKit
import Testing

@testable import Breathnest

@Suite struct AppSmokeTests {
    @Test func appLinksTheKit() {
        #expect(AppVersion(version: "1.0", build: "1").display == "1.0 (1)")
    }
}
