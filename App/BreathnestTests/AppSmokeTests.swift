import BreathnestKit
import Testing

@testable import Breathnest

@Suite struct AppSmokeTests {
    @Test func appLinksTheKit() {
        #expect(AppVersion(version: "1.0", build: nil).version == "1.0")
    }
}
