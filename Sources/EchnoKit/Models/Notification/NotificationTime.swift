import Foundation

/// The heading a notification is listed under, as on Android.
public enum NotificationDay: Sendable, Hashable, CaseIterable {
    case today, yesterday, earlier

    /// The calendar day `date` falls on, from `now`. A time ahead of the
    /// device's clock, which the server's and the phone's can differ by, is
    /// today; no time is earlier.
    public init(_ date: Date?, now: Date, calendar: Calendar) {
        guard let date else {
            self = .earlier
            return
        }
        let day = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: now)
        if day >= today {
            self = .today
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), day >= yesterday {
            self = .yesterday
        } else {
            self = .earlier
        }
    }

    public var title: String {
        switch self {
        case .today: "Today"
        case .yesterday: "Yesterday"
        case .earlier: "Earlier"
        }
    }
}

/// When a notification came, said the way it reads best.
public enum NotificationAge: Sendable, Hashable {
    case justNow
    case minutes(Int)
    case hours(Int)
    case yesterday(Date)
    case onDate(Date)

    /// `nil` when there is no time to say.
    public init?(_ date: Date?, now: Date, calendar: Calendar) {
        guard let date else { return nil }
        let minutes = max(0, Int(now.timeIntervalSince(date) / 60))
        switch NotificationDay(date, now: now, calendar: calendar) {
        case .today:
            self = minutes < 1 ? .justNow : minutes < 60 ? .minutes(minutes) : .hours(minutes / 60)
        case .yesterday:
            // Within the hour still reads as minutes, even across midnight.
            self = minutes < 60 ? .minutes(minutes) : .yesterday(date)
        case .earlier:
            self = .onDate(date)
        }
    }

    /// "Just now", "5 min ago", "2 hr ago", "Yesterday, 9:16 AM",
    /// "30 Aug, 9:16 AM", or "30 Aug 2025, 9:16 AM" for another year: the
    /// wording Android uses.
    public func label(now: Date, calendar: Calendar, locale: Locale) -> String {
        switch self {
        case .justNow:
            return "Just now"
        case .minutes(let minutes):
            return "\(minutes) min ago"
        case .hours(let hours):
            return "\(hours) hr ago"
        case .yesterday(let date):
            return "Yesterday, \(Self.time(date, calendar: calendar, locale: locale))"
        case .onDate(let date):
            let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
            let day = Self.formatter(calendar: calendar, locale: locale)
            day.dateFormat = sameYear ? "d MMM" : "d MMM yyyy"
            return "\(day.string(from: date)), \(Self.time(date, calendar: calendar, locale: locale))"
        }
    }

    private static func time(_ date: Date, calendar: Calendar, locale: Locale) -> String {
        let formatter = formatter(calendar: calendar, locale: locale)
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private static func formatter(calendar: Calendar, locale: Locale) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        return formatter
    }
}

/// Notifications under one heading.
public struct NotificationGroup: Sendable, Hashable, Identifiable {
    public let day: NotificationDay
    public let notifications: [InboxNotification]

    /// The first notification's id: a heading can repeat if a list is out of
    /// order, so the day alone would not be unique.
    public var id: Int64 { notifications.first?.id ?? 0 }
}

extension Array where Element == InboxNotification {

    /// In list order, with a new group wherever the day changes.
    public func groupedByDay(now: Date, calendar: Calendar) -> [NotificationGroup] {
        var groups: [NotificationGroup] = []
        for notification in self {
            let day = NotificationDay(notification.createdAt, now: now, calendar: calendar)
            if let last = groups.last, last.day == day {
                groups[groups.count - 1] = NotificationGroup(day: day, notifications: last.notifications + [notification])
            } else {
                groups.append(NotificationGroup(day: day, notifications: [notification]))
            }
        }
        return groups
    }
}
