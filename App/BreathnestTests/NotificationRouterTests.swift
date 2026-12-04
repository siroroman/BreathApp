import Foundation
import Synchronization
import Testing
import UserNotifications

@testable import Breathnest

@Suite struct NotificationRouterTests {
    private static func emptyCoder() -> NSCoder {
        // swiftlint:disable:next force_try
        try! NSKeyedUnarchiver(forReadingFrom: NSKeyedArchiver.archivedData(withRootObject: "", requiringSecureCoding: false))
    }

    private final class FakeNotification: UNNotification {
        private let content: UNNotificationContent
        init(userInfo: [AnyHashable: Any]) {
            let mutable = UNMutableNotificationContent()
            mutable.userInfo = userInfo
            content = mutable
            super.init(coder: NotificationRouterTests.emptyCoder())!
        }

        required init?(coder: NSCoder) { fatalError() }
        override var request: UNNotificationRequest {
            UNNotificationRequest(identifier: "r.1", content: content, trigger: nil)
        }
    }

    private final class FakeResponse: UNNotificationResponse {
        private let fake: FakeNotification
        init(userInfo: [AnyHashable: Any]) {
            fake = FakeNotification(userInfo: userInfo)
            super.init(coder: NotificationRouterTests.emptyCoder())!
        }

        required init?(coder: NSCoder) { fatalError() }
        override var notification: UNNotification { fake }
        override var actionIdentifier: String { UNNotificationDefaultActionIdentifier }
    }

    @Test func aTapSendsTheExerciseIDToTheDestination() async {
        let router = NotificationRouter()
        let received = Mutex<[String]>([])
        router.route { id in received.withLock { $0.append(id) } }
        await router.userNotificationCenter(
            .current(), didReceive: FakeResponse(userInfo: [UserNotificationReminderNotifier.exerciseIDKey: "box"])
        )
        #expect(received.withLock { $0 } == ["box"])
    }
}
