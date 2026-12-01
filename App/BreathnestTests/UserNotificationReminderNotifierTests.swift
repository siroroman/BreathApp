import BreathnestKit
import Foundation
import Synchronization
import Testing
import UserNotifications

@testable import Breathnest

@Suite struct UserNotificationReminderNotifierTests {
    private struct Refused: Error {}

    private final class Recorder: Sendable {
        private let state = Mutex((added: [String](), failures: [String]()))
        var added: [String] { state.withLock { $0.added } }
        var failures: [String] { state.withLock { $0.failures } }
        func add(_ request: UNNotificationRequest) { state.withLock { $0.added.append(request.identifier) } }
        func fail(_ identifier: String) { state.withLock { $0.failures.append(identifier) } }
    }

    private func requests() -> [ReminderRequest] {
        [1, 2, 3].map {
            ReminderRequest(identifier: "r.\($0)", hour: 7, minute: 30, weekday: $0, exerciseID: "box")
        }
    }

    @Test func aFailedRequestIsReportedAndTheRestAreStillScheduled() async {
        let recorder = Recorder()
        let notifier = UserNotificationReminderNotifier(
            exerciseName: { _ in "Box" },
            add: { request in
                if request.identifier == "r.2" { throw Refused() }
                recorder.add(request)
            },
            report: { identifier, _ in recorder.fail(identifier) }
        )
        await notifier.schedule(requests())
        #expect(recorder.failures == ["r.2"])
        #expect(recorder.added == ["r.1", "r.3"])
    }
}
