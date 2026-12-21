import Foundation

/// One notification in the signed-in user's inbox.
///
/// Named for the inbox because `Notification` is Foundation's, and the app
/// imports both.
public struct InboxNotification: Sendable, Hashable, Identifiable {
    public let id: Int64
    /// What raised it. `nil` for a type the app does not know yet: the
    /// notification still shows, under its own title.
    public let kind: NotificationKind?
    /// `nil` when the backend sent none; the screen names it by its kind.
    public let title: String?
    public let message: String?
    /// The record it is about, kept for opening it once the app has a screen
    /// for it.
    public let subject: NotificationSubject?
    public let isRead: Bool
    /// `nil` when missing or unreadable.
    public let createdAt: Date?

    public init(
        id: Int64,
        kind: NotificationKind? = nil,
        title: String? = nil,
        message: String? = nil,
        subject: NotificationSubject? = nil,
        isRead: Bool = false,
        createdAt: Date? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.message = message
        self.subject = subject
        self.isRead = isRead
        self.createdAt = createdAt
    }

    /// The same notification, read or not.
    public func with(isRead: Bool) -> InboxNotification {
        InboxNotification(
            id: id, kind: kind, title: title, message: message,
            subject: subject, isRead: isRead, createdAt: createdAt
        )
    }
}

/// What raised a notification: the backend's `NotificationType`.
public enum NotificationKind: String, Sendable, Hashable, CaseIterable {
    case leaveSubmitted = "LEAVE_REQUEST_SUBMITTED"
    case leavePendingApproval = "LEAVE_PENDING_APPROVAL"
    case leaveApproved = "LEAVE_APPROVED"
    case leaveRejected = "LEAVE_REJECTED"
    case leaveCancelled = "LEAVE_CANCELLED"
    case leaveBalanceLow = "LEAVE_BALANCE_LOW"
    case leaveReminder = "LEAVE_REMINDER"
    case approvalDelegated = "APPROVAL_DELEGATED"
    case materialLowStock = "MATERIAL_LOW_STOCK"
    case documentReversalApproved = "DOCUMENT_REVERSAL_APPROVED"
    case documentReversalRejected = "DOCUMENT_REVERSAL_REJECTED"

    /// The part of the app it belongs to, shown beside its time.
    public var category: NotificationCategory {
        switch self {
        case .leaveSubmitted, .leavePendingApproval, .leaveApproved, .leaveRejected,
             .leaveCancelled, .leaveBalanceLow, .leaveReminder:
            .leave
        case .approvalDelegated: .approvals
        case .materialLowStock: .materials
        case .documentReversalApproved, .documentReversalRejected: .documents
        }
    }
}

/// The part of the app a notification belongs to.
public enum NotificationCategory: Sendable, Hashable {
    case leave, approvals, materials, documents
}

/// The record a notification is about, as the backend names it:
/// `"LEAVE_REQUEST"` and its id.
public struct NotificationSubject: Sendable, Hashable {
    public let type: String
    public let id: Int64?

    public init(type: String, id: Int64?) {
        self.type = type
        self.id = id
    }
}

// MARK: - Reading the backend's

/// The backend's `NotificationDto`, read by hand rather than through the
/// generated `Components.Schemas.NotificationDto`.
///
/// The schema declares `notificationType` a closed enum, so the generated
/// decoder refuses any type the document does not list, and one new type
/// would fail every page that held it. The backend raises notifications
/// through a generic delivery seam and adds types over time. Here the type is
/// a string, and an unknown one leaves the notification without a kind.
/// `InboxNotificationTests` checks that the app still knows every listed type.
///
/// Lenient like Android's mapping: only the id is required. `readAt` and the
/// recipient are not read; the recipient is always the caller.
struct NotificationRecord: Decodable {
    let id: Int64
    let notificationType: String?
    let title: String?
    let message: String?
    let entityType: String?
    let entityId: Int64?
    let isRead: Bool?
    let createdAt: Date?

    private enum CodingKeys: String, CodingKey {
        case id, notificationType, title, message, entityType, entityId, isRead, createdAt
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int64.self, forKey: .id)
        notificationType = try? container.decodeIfPresent(String.self, forKey: .notificationType)
        title = try? container.decodeIfPresent(String.self, forKey: .title)
        message = try? container.decodeIfPresent(String.self, forKey: .message)
        entityType = try? container.decodeIfPresent(String.self, forKey: .entityType)
        entityId = try? container.decodeIfPresent(Int64.self, forKey: .entityId)
        isRead = try? container.decodeIfPresent(Bool.self, forKey: .isRead)
        // A time that will not parse costs the notification its time, not
        // the page its notifications.
        createdAt = try? container.decodeIfPresent(Date.self, forKey: .createdAt)
    }
}

/// Spring's page envelope around ``NotificationRecord``s.
struct NotificationPageRecord: Decodable {
    let content: [NotificationRecord]?
    let number: Int?
    let last: Bool?
    let totalElements: Int?
}

extension InboxNotification {
    init(_ record: NotificationRecord) {
        self.init(
            id: record.id,
            kind: record.notificationType.flatMap {
                NotificationKind(rawValue: $0.trimmingCharacters(in: .whitespaces).uppercased())
            },
            title: record.title.nonBlank,
            message: record.message.nonBlank,
            subject: record.entityType.nonBlank.map { NotificationSubject(type: $0, id: record.entityId) },
            // One that does not say is read, so it never holds the bell up.
            isRead: record.isRead != false,
            createdAt: record.createdAt
        )
    }
}

extension Page where Item == InboxNotification {

    /// No content is an empty page, and a page that does not say it is the
    /// last is the last, as for ``ProjectSummary``.
    init(_ record: NotificationPageRecord) {
        self.init(
            items: (record.content ?? []).map(InboxNotification.init),
            number: record.number ?? 0,
            hasMore: record.last == false,
            totalCount: record.totalElements
        )
    }
}

private extension Optional<String> {
    /// Trimmed, or `nil` when blank.
    var nonBlank: String? {
        guard let text = self?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}
