import Foundation
import Testing
@testable import EchnoKit

/// Kochi's calendar, so a day boundary falls where a user there sees it.
private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
    return calendar
}()

private let locale = Locale(identifier: "en_IN")

/// 20 Dec 2026, 11:30 in Kochi.
private let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 11, minute: 30))!

private func ago(minutes: Int) -> Date { now.addingTimeInterval(-Double(minutes) * 60) }

private func on(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private func label(_ date: Date?) -> String? {
    NotificationAge(date, now: now, calendar: calendar)?.label(now: now, calendar: calendar, locale: locale)
}

/// The short time the locale writes, so the test does not restate it.
private func time(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.timeZone = calendar.timeZone
    formatter.locale = locale
    formatter.dateStyle = .none
    formatter.timeStyle = .short
    return formatter.string(from: date)
}

@Suite("Notification time")
struct NotificationTimeTests {

    // MARK: Day groups

    @Test("Earlier today is Today")
    func today() {
        #expect(NotificationDay(on(2026, 12, 20, 0, 5), now: now, calendar: calendar) == .today)
    }

    @Test("The calendar day before is Yesterday")
    func yesterday() {
        #expect(NotificationDay(on(2026, 12, 19, 23, 50), now: now, calendar: calendar) == .yesterday)
    }

    @Test("Before yesterday, or with no time, is Earlier")
    func earlier() {
        #expect(NotificationDay(on(2026, 12, 18, 23, 59), now: now, calendar: calendar) == .earlier)
        #expect(NotificationDay(nil, now: now, calendar: calendar) == .earlier)
    }

    @Test("A time ahead of the device's clock is today, just now")
    func future() {
        // The server's clock and the phone's differ.
        let ahead = now.addingTimeInterval(90)
        #expect(NotificationDay(ahead, now: now, calendar: calendar) == .today)
        #expect(label(ahead) == "Just now")
    }

    @Test("Notifications are grouped under a heading wherever the day changes")
    func grouping() {
        let notifications = [
            InboxNotification(id: 1, createdAt: ago(minutes: 5)),
            InboxNotification(id: 2, createdAt: ago(minutes: 90)),
            InboxNotification(id: 3, createdAt: on(2026, 12, 19, 9, 0)),
            InboxNotification(id: 4, createdAt: on(2026, 11, 2, 9, 0)),
            InboxNotification(id: 5),
        ]
        let groups = notifications.groupedByDay(now: now, calendar: calendar)
        #expect(groups.map(\.day) == [.today, .yesterday, .earlier])
        #expect(groups.map { $0.notifications.map(\.id) } == [[1, 2], [3], [4, 5]])
    }

    // MARK: Labels

    @Test("Under a minute ago is Just now")
    func justNow() {
        #expect(label(now.addingTimeInterval(-59)) == "Just now")
    }

    @Test("Under an hour ago is counted in minutes")
    func minutes() {
        #expect(label(ago(minutes: 5)) == "5 min ago")
    }

    @Test("Earlier today is counted in whole hours")
    func hours() {
        #expect(label(ago(minutes: 150)) == "2 hr ago")
    }

    @Test("Within the hour is minutes, even across midnight")
    func minutesAcrossMidnight() {
        let justAfterMidnight = on(2026, 12, 20, 0, 10)
        let fifteenBefore = on(2026, 12, 19, 23, 55)
        let age = NotificationAge(fifteenBefore, now: justAfterMidnight, calendar: calendar)
        #expect(age == .minutes(15))
    }

    @Test("Yesterday gives the time")
    func yesterdayLabel() {
        let date = on(2026, 12, 19, 9, 16)
        #expect(label(date) == "Yesterday, \(time(date))")
    }

    @Test("Earlier this year gives the day and month, then the time")
    func thisYear() {
        let date = on(2026, 8, 30, 9, 16)
        #expect(label(date) == "30 Aug, \(time(date))")
    }

    @Test("Another year gives the year too")
    func otherYear() {
        let date = on(2025, 8, 30, 9, 16)
        #expect(label(date) == "30 Aug 2025, \(time(date))")
    }

    @Test("No time is no label")
    func noTime() {
        #expect(label(nil) == nil)
    }
}
