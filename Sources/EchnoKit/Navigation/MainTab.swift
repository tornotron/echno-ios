import Foundation

/// A section of the signed-in app: one tab on iPhone, one sidebar item on iPad.
///
/// echno-android's `TopLevelDestination`, so someone who uses both apps finds
/// each section in the same place. Five, which is as many as an iPhone tab bar
/// shows before iOS folds the rest into a More tab of its own; everything else
/// is reached from ``menu``.
public enum MainTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case home
    case projects
    case scan
    case notifications
    case menu

    public var id: String { rawValue }

    /// Where a signed-in launch opens.
    public static let initial: MainTab = .home

    /// Title case: these are labels.
    public var title: String {
        switch self {
        case .home: "Home"
        case .projects: "Projects"
        case .scan: "Scan"
        case .notifications: "Notifications"
        case .menu: "Menu"
        }
    }

    public var symbol: String {
        switch self {
        case .home: "house"
        case .projects: "folder"
        case .scan: "qrcode.viewfinder"
        case .notifications: "bell"
        case .menu: "line.3.horizontal"
        }
    }
}
