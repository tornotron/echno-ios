import Foundation
import Observation

/// What the inspection screens need from a service.
public protocol InspectionWorking: Sendable {
    func inspections(page: Int, size: Int, filter: InspectionFilter) async throws -> Page<InspectionSummary>
    func inspection(_ id: String) async throws -> Inspection
    func record(
        inspection id: String,
        item itemID: String,
        status: CheckItemStatus?,
        remarks: String?,
        measurement: String?
    ) async throws -> Inspection
    func addPhotos(_ photos: [PhotoUpload], inspection id: String, item itemID: String) async throws -> Inspection
    func addPhotos(_ photos: [PhotoUpload], inspection id: String, defect defectID: String) async throws -> Inspection
    func removePhoto(_ key: String, inspection id: String, item itemID: String) async throws -> Inspection
    func submit(_ id: String, version: Int64?) async throws -> Inspection
    func create(_ draft: InspectionDraft) async throws -> Inspection
    func history(inspection id: String, page: Int) async throws -> Page<InspectionEvent>
    func evidence(inspection id: String) async throws -> [EvidenceFile]
    func report(inspection id: String) async throws -> Data
}

extension InspectionService: InspectionWorking {}

/// What the NCR screens need from a service.
public protocol NcrWorking: Sendable {
    func ncrs(page: Int, size: Int, filter: NcrFilter) async throws -> Page<Ncr>
    func ncr(_ id: String) async throws -> Ncr
    func create(_ draft: NcrDraft) async throws -> Ncr
    func assign(_ id: String, to siteEngineerID: Int64, targetDate: CalendarDay?) async throws -> Ncr
    func completeCorrectiveAction(_ id: String, remarks: String) async throws -> Ncr
    func verify(_ id: String, remarks: String) async throws -> Ncr
    func reject(_ id: String, remarks: String) async throws -> Ncr
    func reopen(_ id: String, remarks: String) async throws -> Ncr
    func close(_ id: String) async throws -> Ncr
    func history(ncr id: String, page: Int) async throws -> Page<InspectionEvent>
    func punchList(inspection inspectionID: String?) async throws -> Data
}

extension NcrService: NcrWorking {}

/// What the access store and the employee picker need from a service.
public protocol AccessLoading: Sendable {
    func currentAccess() async throws -> UserAccess
    func employees(matching search: String, limit: Int) async throws -> [EmployeeOption]
}

extension AccessService: AccessLoading {}

/// What the signed-in user may do in the selected organization.
///
/// Loaded once per organization and kept. While it is unknown, not yet
/// loaded or failed to load, ``can(_:_:projectID:)`` says yes: the server
/// checks every action anyway, and refusing to show an action the user may
/// well hold would leave them stuck with no way to try.
@Observable
@MainActor
public final class AccessStore {
    public private(set) var access: UserAccess?
    public private(set) var isLoading = false
    public private(set) var error: (any Error)?

    private let loader: any AccessLoading
    private var generation = 0

    public init(loader: any AccessLoading) {
        self.loader = loader
    }

    public func load() async {
        guard access == nil, !isLoading else { return }
        generation &+= 1
        let generation = self.generation
        isLoading = true
        error = nil
        do {
            let access = try await loader.currentAccess()
            guard generation == self.generation else { return }
            self.access = access
        } catch {
            guard generation == self.generation else { return }
            if !ProjectStore.isCancellation(error) { self.error = error }
        }
        isLoading = false
    }

    /// Whether to offer `area:action`, on `projectID` when given.
    public func can(_ area: String, _ action: String, projectID: Int64? = nil) -> Bool {
        access?.can(area, action, projectID: projectID) ?? true
    }

    /// The user's employee record here, once known.
    public var employeeID: Int64? { access?.employeeID }

    public func clear() {
        generation &+= 1
        access = nil
        isLoading = false
        error = nil
    }
}

extension AccessStore: TenantScopedStore {}

/// Everything the inspections module keeps for the selected organization,
/// and the services its screens act through.
///
/// One object in the environment rather than five: the module's screens need
/// all of it, and the session clears it as one on a switch or a sign-out.
@Observable
@MainActor
public final class InspectionModule {
    public let inspections: InspectionListStore
    public let ncrs: NcrListStore
    public let access: AccessStore
    public let work: any InspectionWorking
    public let ncrWork: any NcrWorking
    public let people: any AccessLoading

    public init(work: any InspectionWorking, ncrWork: any NcrWorking, people: any AccessLoading) {
        self.work = work
        self.ncrWork = ncrWork
        self.people = people
        self.inspections = InspectionListStore(filter: InspectionFilter(), pageSize: InspectionService.defaultPageSize) {
            try await work.inspections(page: $0, size: $1, filter: $2)
        }
        self.ncrs = NcrListStore(filter: NcrFilter(), pageSize: NcrService.defaultPageSize) {
            try await ncrWork.ncrs(page: $0, size: $1, filter: $2)
        }
        self.access = AccessStore(loader: people)
    }

    /// A module that reaches nothing, for a session built without one.
    public static func unavailable() -> InspectionModule {
        let none = Unavailable()
        return InspectionModule(work: none, ncrWork: none, people: none)
    }
}

extension InspectionModule: TenantScopedStore {
    public func clear() {
        inspections.clear()
        ncrs.clear()
        access.clear()
    }
}

/// Answers every call with a failure that says why.
private struct Unavailable: InspectionWorking, NcrWorking, AccessLoading {
    private var failure: APIError { APIError(message: "Inspections are not available in this session.", status: 0) }
    func inspections(page: Int, size: Int, filter: InspectionFilter) async throws -> Page<InspectionSummary> { throw failure }
    func inspection(_ id: String) async throws -> Inspection { throw failure }
    func record(inspection id: String, item itemID: String, status: CheckItemStatus?, remarks: String?, measurement: String?) async throws
        -> Inspection
    { throw failure }
    func addPhotos(_ photos: [PhotoUpload], inspection id: String, item itemID: String) async throws -> Inspection { throw failure }
    func addPhotos(_ photos: [PhotoUpload], inspection id: String, defect defectID: String) async throws -> Inspection { throw failure }
    func removePhoto(_ key: String, inspection id: String, item itemID: String) async throws -> Inspection { throw failure }
    func submit(_ id: String, version: Int64?) async throws -> Inspection { throw failure }
    func create(_ draft: InspectionDraft) async throws -> Inspection { throw failure }
    func ncrs(page: Int, size: Int, filter: NcrFilter) async throws -> Page<Ncr> { throw failure }
    func ncr(_ id: String) async throws -> Ncr { throw failure }
    func create(_ draft: NcrDraft) async throws -> Ncr { throw failure }
    func assign(_ id: String, to siteEngineerID: Int64, targetDate: CalendarDay?) async throws -> Ncr { throw failure }
    func completeCorrectiveAction(_ id: String, remarks: String) async throws -> Ncr { throw failure }
    func verify(_ id: String, remarks: String) async throws -> Ncr { throw failure }
    func reject(_ id: String, remarks: String) async throws -> Ncr { throw failure }
    func reopen(_ id: String, remarks: String) async throws -> Ncr { throw failure }
    func close(_ id: String) async throws -> Ncr { throw failure }
    func history(inspection id: String, page: Int) async throws -> Page<InspectionEvent> { throw failure }
    func evidence(inspection id: String) async throws -> [EvidenceFile] { throw failure }
    func report(inspection id: String) async throws -> Data { throw failure }
    func history(ncr id: String, page: Int) async throws -> Page<InspectionEvent> { throw failure }
    func punchList(inspection inspectionID: String?) async throws -> Data { throw failure }
    func currentAccess() async throws -> UserAccess { throw failure }
    func employees(matching search: String, limit: Int) async throws -> [EmployeeOption] { throw failure }
}
