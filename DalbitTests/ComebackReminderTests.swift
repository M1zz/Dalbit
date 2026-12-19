import XCTest
@testable import Dalbit

/// 잠잘 시간 알림은 오늘 그 시각이 지났으면 내일 그 시각에 울린다.
final class ComebackReminderTests: XCTestCase {
    func testNextFireIsTodayOrTomorrowAtBedtime() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 20))!
        let lateNight = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 23))!
        XCTAssertEqual(ComebackReminder.nextFire(after: evening, minutes: 22 * 60 + 30, calendar: calendar),
                       calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 22, minute: 30)))
        XCTAssertEqual(ComebackReminder.nextFire(after: lateNight, minutes: 22 * 60 + 30, calendar: calendar),
                       calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 22, minute: 30)))
    }
}
