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

    /// Drawn as the round navy button in the middle of the bar, standing above
    /// it, and at the head of the rail — the one action someone on site
    /// reaches for, rather than a place to read.
    public var isRaised: Bool { self == .scan }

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

/// How the tabs are laid out: a bar along the bottom, or a rail down the
/// leading edge.
///
/// The rail is for a wide window on its side, where a bar would stretch
/// five items across a long edge and cost height that landscape is short of.
/// The threshold is the same 840 points the Android app switches at; requiring
/// the window to be wider than it is tall as well keeps an upright 13-inch
/// iPad (1032 points wide) on the bar, as an upright Android tablet is.
public enum MainNavigationStyle: Equatable, Sendable {
    case bar
    case rail

    /// The narrowest window that gets the rail.
    public static let railMinimumWidth: Double = 840

    public init(width: Double, height: Double) {
        self = width >= Self.railMinimumWidth && width > height ? .rail : .bar
    }
}
