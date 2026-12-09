import Foundation

/// A group of rows in the Menu, under its label, in the order the Menu shows
/// them. echno-android's `MenuGroup`.
public enum MenuGroup: CaseIterable, Hashable, Sendable {
    case workspace
    case reporting
    case myEchno
    case settings

    public var title: String {
        switch self {
        case .workspace: "Workspace"
        case .reporting: "Reporting"
        case .myEchno: "My Echno"
        case .settings: "Settings"
        }
    }
}

/// A place in the Menu that is not built yet — echno-android's `MenuFeature`,
/// with the same names, descriptions and tones so the two Menus read alike.
///
/// Its row opens a Coming Soon page with its name and description. When the
/// module lands, remove it from here and give its row the real screen. Rows
/// show in declaration order within their ``group``; ``settings`` has no group,
/// because it is the gear at the top of the Menu rather than a row.
public enum MenuFeature: String, CaseIterable, Identifiable, Hashable, Sendable {
    case people
    case assets
    case materials
    case procurement
    case inspections
    case documents
    case compliance
    case finance

    case reports
    case approvals

    case tasks
    case saved
    case offline

    case notificationSettings
    case security
    case companySettings
    case help
    case about

    case settings

    public var id: String { rawValue }

    /// The places in `group`, in the order they show.
    public static func features(in group: MenuGroup) -> [MenuFeature] {
        allCases.filter { $0.group == group }
    }

    public var group: MenuGroup? {
        switch self {
        case .people, .assets, .materials, .procurement, .inspections, .documents, .compliance, .finance:
            .workspace
        case .reports, .approvals:
            .reporting
        case .tasks, .saved, .offline:
            .myEchno
        case .notificationSettings, .security, .companySettings, .help, .about:
            .settings
        case .settings:
            nil
        }
    }

    public var title: String {
        switch self {
        case .people: "People"
        case .assets: "Assets"
        case .materials: "Materials"
        case .procurement: "Procurement"
        case .inspections: "Inspections & QA/QC"
        case .documents: "Documents"
        case .compliance: "Compliance"
        case .finance: "Finance"
        case .reports: "Reports & Analytics"
        case .approvals: "Approvals"
        case .tasks: "My Tasks"
        case .saved: "Saved / Recent"
        case .offline: "Offline & Sync"
        case .notificationSettings: "Notifications"
        case .security: "Permissions & Security"
        case .companySettings: "Company Settings"
        case .help: "Help & Support"
        case .about: "About Echno"
        case .settings: "Settings"
        }
    }

    /// The line under the name: what is there. Sentence case, as prose.
    public var description: String {
        switch self {
        case .people: "Employees, workers, attendance and leave"
        case .assets: "Equipment, vehicles, maintenance and utilisation"
        case .materials: "Inventory, stock, consumption and transfers"
        case .procurement: "Purchase requests, POs, GRNs and vendors"
        case .inspections: "Inspections, NCRs, observations and approvals"
        case .documents: "Drawings, contracts, reports and warranties"
        case .compliance: "Statutory approvals, permits and compliance records"
        case .finance: "Bills, certifications, deductions and payments"
        case .reports: "Project performance, progress and financial reports"
        case .approvals: "Items awaiting your approval across all projects"
        case .tasks: "Everything assigned to you across projects"
        case .saved: "Recently viewed projects, records and documents"
        case .offline: "Offline records, sync status and conflicts"
        case .notificationSettings: "Manage your notification preferences"
        case .security: "Account security and access"
        case .companySettings: "Company profile, users and configuration"
        case .help: "Get help, FAQs and contact support"
        case .about: "App version and legal information"
        case .settings: "Preferences for the app and your account"
        }
    }

    /// What its Coming Soon page says.
    public var comingSoonMessage: String {
        "\(title) will be available in a later update."
    }

    /// The colour of its icon tile. It only sets rows apart; the words say
    /// what each one does.
    public var tone: Tone {
        switch self {
        case .people, .materials, .reports, .offline, .companySettings, .help, .about: .info
        case .assets, .compliance, .saved, .notificationSettings: .warning
        case .procurement, .finance, .approvals, .tasks: .success
        case .inspections, .documents: .violet
        case .security, .settings: .navy
        }
    }

    /// An SF Symbol chosen for the meaning of Android's icon, not its shape.
    public var symbol: String {
        switch self {
        case .people: "person.2"
        case .assets: "wrench.and.screwdriver"
        case .materials: "shippingbox"
        case .procurement: "cart"
        case .inspections: "checkmark.seal"
        case .documents: "doc.text"
        case .compliance: "checkmark.shield"
        case .finance: "indianrupeesign.circle"
        case .reports: "chart.bar"
        case .approvals: "checkmark.circle"
        case .tasks: "checklist"
        case .saved: "bookmark"
        case .offline: "arrow.triangle.2.circlepath"
        case .notificationSettings: "bell.badge"
        case .security: "lock"
        case .companySettings: "building.2"
        case .help: "questionmark.circle"
        case .about: "info.circle"
        case .settings: "gearshape"
        }
    }
}
