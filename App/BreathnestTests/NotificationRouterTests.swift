import Foundation
import Synchronization
import Testing
import UserNotifications

@testable import Breathnest

@Suite struct NotificationRouterTests {
    /// An empty archive: `UNNotification` and `UNNotificationResponse` have no public initializer, so the fakes
    /// below decode from it and override what the router reads.
    private static func emptyCoder() throws -> NSCoder {
        try NSKeyedUnarchiver(
            forReadingFrom: NSKeyedArchiver.archivedData(withRootObject: "", requiringSecureCoding: false)
        )
    }

    private final class FakeNotification: UNNotification {
        private let content: UNNotificationContent

        init?(userInfo: [AnyHashable: Any]) {
            let mutable = UNMutableNotificationContent()
            mutable.userInfo = userInfo
            content = mutable
            guard let coder = try? NotificationRouterTests.emptyCoder() else { return nil }
            super.init(coder: coder)
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) { nil }

        override var request: UNNotificationRequest {
            UNNotificationRequest(identifier: "r.1", content: content, trigger: nil)
        }
    }

    private final class FakeResponse: UNNotificationResponse {
        private let fake: FakeNotification

        init?(userInfo: [AnyHashable: Any]) {
            guard let fake = FakeNotification(userInfo: userInfo),
                  let coder = try? NotificationRouterTests.emptyCoder()
            else { return nil }
            self.fake = fake
            super.init(coder: coder)
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) { nil }

        override var notification: UNNotification { fake }
        override var actionIdentifier: String { UNNotificationDefaultActionIdentifier }
    }

    @Test func aTapSendsTheExerciseIDToTheDestination() async throws {
        let router = NotificationRouter()
        let received = Mutex<[String]>([])
        router.route { id in received.withLock { $0.append(id) } }
        let response = try #require(FakeResponse(userInfo: [UserNotificationReminderNotifier.exerciseIDKey: "box"]))
        await router.userNotificationCenter(.current(), didReceive: response)
        #expect(received.withLock { $0 } == ["box"])
    }

    /// The system calls the Objective-C variant and UIKit asserts that its handler runs on the main thread: a handler
    /// called from the cooperative pool aborts the app on a tap on a Reminder (#243).
    @Test func aTapFinishesOnTheMainThread() async throws {
        let router: any UNUserNotificationCenterDelegate = NotificationRouter()
        let response = try #require(FakeResponse(userInfo: [UserNotificationReminderNotifier.exerciseIDKey: "box"]))
        let onMain = await withCheckedContinuation { finished in
            router.userNotificationCenter?(.current(), didReceive: response) {
                finished.resume(returning: Thread.isMainThread)
            }
        }
        #expect(onMain)
    }

    @Test func aReminderShownInTheAppFinishesOnTheMainThread() async throws {
        let router: any UNUserNotificationCenterDelegate = NotificationRouter()
        let response = try #require(FakeResponse(userInfo: [UserNotificationReminderNotifier.exerciseIDKey: "box"]))
        let onMain = await withCheckedContinuation { finished in
            router.userNotificationCenter?(.current(), willPresent: response.notification) { _ in
                finished.resume(returning: Thread.isMainThread)
            }
        }
        #expect(onMain)
    }
}
