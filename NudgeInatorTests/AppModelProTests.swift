import Foundation
import NudgeEngine
import Testing
@testable import NudgeInator

/// Pro through the app model (#475): launch checks it, and App opened checks it again, so a
/// purchase refunded or revoked while the app was closed returns it to free on the next open.
@MainActor
struct AppModelProTests {
    let clock = FakeClock(now: NewYork.local(2026, 10, 15, 8))
    let purchasing = FakeProPurchasing(owns: true)

    func launchedModel() async -> AppModel {
        let clock = clock
        let model = AppModel(
            clock: clock,
            openStore: { try ReminderStore(location: .inMemory) },
            notifications: NotificationAdapter(center: FakeNotificationCenter(), clock: clock),
            alarms: AlarmAdapter(manager: FakeAlarmManager(), clock: clock),
            settingsRecords: .temporary(),
            doneQueue: .temporary,
            pro: ProModel(purchasing: purchasing),
            timeZone: NewYork.timeZone
        )
        await model.launch()
        await model.waitUntilApplied()
        return model
    }

    @Test func launchChecksPro() async {
        let model = await launchedModel()
        #expect(model.pro.isPro)
    }

    @Test func aPurchaseRevokedWhileClosedIsFreeOnTheNextOpen() async {
        let model = await launchedModel()
        purchasing.owns = false
        await model.appOpened()
        #expect(!model.pro.isPro)
    }
}
