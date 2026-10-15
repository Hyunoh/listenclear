import XCTest
@testable import ListenCore

final class ExpiryReminderTests: XCTestCase {
    private let created = Date(timeIntervalSince1970: 1_760_000_000)

    func testFreeAccountGetsTwoReminders() {
        let info = ProvisioningInfo(creationDate: created, expirationDate: created.addingTimeInterval(7 * 86400))
        let plan = ExpiryReminder.plan(for: info, now: created)
        XCTAssertEqual(plan.map(\.id), ["expiry.24h", "expiry.2h"])
        XCTAssertEqual(plan[0].fireDate, info.expirationDate.addingTimeInterval(-24 * 3600))
        XCTAssertEqual(plan[1].fireDate, info.expirationDate.addingTimeInterval(-2 * 3600))
        XCTAssertTrue(plan[0].title.contains("24시간"))
    }

    func testPastRemindersAreSkipped() {
        let info = ProvisioningInfo(creationDate: created, expirationDate: created.addingTimeInterval(7 * 86400))
        let now = info.expirationDate.addingTimeInterval(-10 * 3600)   // 만료 10시간 전
        XCTAssertEqual(ExpiryReminder.plan(for: info, now: now).map(\.id), ["expiry.2h"])
        XCTAssertTrue(ExpiryReminder.plan(for: info, now: info.expirationDate).isEmpty)
    }

    func testPaidAccountOrUnknownGetsNone() {
        let paid = ProvisioningInfo(creationDate: created, expirationDate: created.addingTimeInterval(365 * 86400))
        XCTAssertTrue(ExpiryReminder.plan(for: paid, now: created).isEmpty)
        XCTAssertTrue(ExpiryReminder.plan(for: nil, now: created).isEmpty)
    }
}
