import Foundation
import EchnoAPI

/// What the signed-in user may do in the selected organization, for deciding
/// which actions to offer.
///
/// Read from `GET /api/v1/access/current-user-access`. Display only: every
/// endpoint checks again on the server, so an action shown here can still be
/// refused, and the screen says why when it is.
public struct UserAccess: Sendable, Hashable {
    /// The user's employee record in the organization.
    public let employeeID: Int64?
    /// Each permission held across the organization, as `area:action`, with
    /// the scopes it covers (`ALL`, `ASSIGNED_PROJECTS`, `RELATED`, `OWN`).
    public let grants: [String: Set<String>]
    /// For each project id, the permissions held only on that project.
    public let projectGrants: [Int64: [String: Set<String>]]

    public init(
        employeeID: Int64? = nil,
        grants: [String: Set<String>] = [:],
        projectGrants: [Int64: [String: Set<String>]] = [:]
    ) {
        self.employeeID = employeeID
        self.grants = grants
        self.projectGrants = projectGrants
    }

    /// Whether the user holds `area:action` across the organization, or on
    /// `projectID` when one is given.
    public func can(_ area: String, _ action: String, projectID: Int64? = nil) -> Bool {
        let key = "\(area):\(action)"
        if grants[key]?.isEmpty == false { return true }
        if let projectID, projectGrants[projectID]?[key]?.isEmpty == false { return true }
        return false
    }
}

extension UserAccess {
    init(_ dto: Components.Schemas.CurrentUserAccessDto) {
        let grants = (dto.grants?.additionalProperties ?? [:]).mapValues { Set($0) }
        var projectGrants: [Int64: [String: Set<String>]] = [:]
        for (project, held) in dto.projectGrants?.additionalProperties ?? [:] {
            // Keys are project ids as JSON object keys, so strings on the wire.
            guard let id = Int64(project) else { continue }
            projectGrants[id] = held.additionalProperties.mapValues { Set($0) }
        }
        self.init(employeeID: dto.employeeId, grants: grants, projectGrants: projectGrants)
    }
}

/// An employee as a picker lists them: for the inspector on a new inspection
/// and the site engineer on an NCR.
public struct EmployeeOption: Sendable, Hashable, Identifiable {
    /// The employee record's id, which requests carry.
    public let id: Int64
    public let name: String
    public let designation: String?

    public init(id: Int64, name: String, designation: String? = nil) {
        self.id = id
        self.name = name
        self.designation = designation
    }
}

extension EmployeeOption {
    /// `nil` for a row with no id or name: there is nothing to pick.
    init?(_ dto: Components.Schemas.EmployeeLookupDto) {
        guard let id = dto.id,
              let name = dto.employeeName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty
        else { return nil }
        let designation = dto.designation?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(id: id, name: name, designation: designation?.isEmpty == false ? designation : nil)
    }
}
