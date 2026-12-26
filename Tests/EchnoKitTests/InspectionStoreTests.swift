import Foundation
import Testing
@testable import EchnoKit

/// An in-memory service for the stores' tests: answers from what each test
/// sets, and keeps what it was asked.
actor FakeInspectionWork: InspectionWorking, NcrWorking, AccessLoading {
    var inspectionAnswer: Result<Inspection, any Error>
    var submitAnswer: Result<Inspection, any Error>?
    var ncrAnswer: Result<Ncr, any Error> = .failure(APIError(message: "unset", status: 0))
    var accessAnswer: Result<UserAccess, any Error> = .success(UserAccess())
    var pages: [Int: Page<InspectionSummary>] = [:]
    private(set) var calls: [String] = []
    private(set) var filters: [InspectionFilter] = []

    init(inspection: Inspection) {
        self.inspectionAnswer = .success(inspection)
    }

    func set(submit: Result<Inspection, any Error>) { submitAnswer = submit }
    func set(inspection: Result<Inspection, any Error>) { inspectionAnswer = inspection }
    func set(ncr: Result<Ncr, any Error>) { ncrAnswer = ncr }
    func set(access: Result<UserAccess, any Error>) { accessAnswer = access }
    func set(page: Page<InspectionSummary>, at number: Int) { pages[number] = page }

    func inspections(page: Int, size: Int, filter: InspectionFilter) async throws -> Page<InspectionSummary> {
        calls.append("list \(page)")
        filters.append(filter)
        return pages[page] ?? Page(items: [], number: page, hasMore: false, totalCount: nil)
    }
    func inspection(_ id: String) async throws -> Inspection { calls.append("get"); return try inspectionAnswer.get() }
    func record(inspection id: String, item itemID: String, status: CheckItemStatus?, remarks: String?, measurement: String?) async throws
        -> Inspection
    {
        calls.append("record \(itemID) \(status?.rawValue ?? "-")")
        return try inspectionAnswer.get()
    }
    func addPhotos(_ photos: [PhotoUpload], inspection id: String, item itemID: String) async throws -> Inspection {
        calls.append("photos \(itemID) \(photos.count)")
        return try inspectionAnswer.get()
    }
    func addPhotos(_ photos: [PhotoUpload], inspection id: String, defect defectID: String) async throws -> Inspection {
        calls.append("defect photos \(defectID)")
        return try inspectionAnswer.get()
    }
    func removePhoto(_ key: String, inspection id: String, item itemID: String) async throws -> Inspection {
        calls.append("remove \(key)")
        return try inspectionAnswer.get()
    }
    func submit(_ id: String, version: Int64?) async throws -> Inspection {
        calls.append("submit \(version.map(String.init) ?? "-")")
        return try (submitAnswer ?? inspectionAnswer).get()
    }
    func create(_ draft: InspectionDraft) async throws -> Inspection { calls.append("create"); return try inspectionAnswer.get() }
    func ncrs(page: Int, size: Int, filter: NcrFilter) async throws -> Page<Ncr> {
        Page(items: [], number: 0, hasMore: false, totalCount: nil)
    }
    func ncr(_ id: String) async throws -> Ncr { calls.append("ncr"); return try ncrAnswer.get() }
    func create(_ draft: NcrDraft) async throws -> Ncr { calls.append("create ncr"); return try ncrAnswer.get() }
    func assign(_ id: String, to siteEngineerID: Int64, targetDate: CalendarDay?) async throws -> Ncr {
        calls.append("assign \(siteEngineerID)"); return try ncrAnswer.get()
    }
    func completeCorrectiveAction(_ id: String, remarks: String) async throws -> Ncr {
        calls.append("complete"); return try ncrAnswer.get()
    }
    func verify(_ id: String, remarks: String) async throws -> Ncr { calls.append("verify"); return try ncrAnswer.get() }
    func reject(_ id: String, remarks: String) async throws -> Ncr { calls.append("reject"); return try ncrAnswer.get() }
    func reopen(_ id: String, remarks: String) async throws -> Ncr { calls.append("reopen"); return try ncrAnswer.get() }
    func close(_ id: String) async throws -> Ncr { calls.append("close"); return try ncrAnswer.get() }
    func history(inspection id: String, page: Int) async throws -> Page<InspectionEvent> {
        Page(items: [], number: 0, hasMore: false, totalCount: nil)
    }
    func evidence(inspection id: String) async throws -> [EvidenceFile] { [] }
    func report(inspection id: String) async throws -> Data { Data("%PDF".utf8) }
    func history(ncr id: String, page: Int) async throws -> Page<InspectionEvent> {
        Page(items: [], number: 0, hasMore: false, totalCount: nil)
    }
    func punchList(inspection inspectionID: String?) async throws -> Data { Data("%PDF".utf8) }
    func currentAccess() async throws -> UserAccess { calls.append("access"); return try accessAnswer.get() }
    func employees(matching search: String, limit: Int) async throws -> [EmployeeOption] { [] }
}

private func item(_ id: String, _ status: CheckItemStatus, remarks: String? = nil, required: Bool = false, photos: Int = 0)
    -> Inspection.CheckItem
{
    Inspection.CheckItem(
        id: id, category: "Formwork", checkPoint: "Check \(id)", status: status, remarks: remarks,
        photosRequired: required, photos: (0..<photos).map { .init(key: "k\($0)", url: nil) }
    )
}

private func inspection(_ items: [Inspection.CheckItem], status: InspectionStatus = .inProgress, version: Int64 = 3) -> Inspection {
    Inspection(id: "i-1", number: "INS-1", title: "Slab", status: status, type: .quality, version: version, checkItems: items)
}

private func summary(_ id: String) -> InspectionSummary {
    InspectionSummary(id: id, number: id, title: id, status: .scheduled, type: .quality)
}

@Suite("Inspection stores")
@MainActor
struct InspectionStoreTests {

    @Test("The list loads once, and a new filter starts from the first page")
    func listFilters() async {
        let work = FakeInspectionWork(inspection: inspection([]))
        await work.set(page: Page(items: [summary("a"), summary("b")], number: 0, hasMore: true, totalCount: 3), at: 0)
        await work.set(page: Page(items: [summary("b"), summary("c")], number: 1, hasMore: false, totalCount: nil), at: 1)
        let store = InspectionListStore(filter: InspectionFilter()) { try await work.inspections(page: $0, size: $1, filter: $2) }

        await store.load()
        await store.load()
        #expect(store.items.map(\.id) == ["a", "b"])
        await store.loadMore()
        // A row that shifted between pages is shown once.
        #expect(store.items.map(\.id) == ["a", "b", "c"])
        #expect(!store.hasMore)

        await store.apply(InspectionFilter(status: .completed))
        #expect(await work.calls == ["list 0", "list 1", "list 0"])
        #expect(await work.filters.last?.status == .completed)
        #expect(store.filter.status == .completed)

        store.clear()
        #expect(store.items.isEmpty)
        #expect(store.filter == InspectionFilter())
    }

    @Test("Recording replaces the copy shown with the server's answer")
    func recordReplaces() async throws {
        let work = FakeInspectionWork(inspection: inspection([item("c-1", .passed)]))
        let store = InspectionDetailStore(id: "i-1", work: work, inspection: inspection([item("c-1", .pending)]))
        var changed: [Inspection] = []
        store.onChange = { changed.append($0) }
        await store.record(try #require(store.inspection?.checkItems.first), status: .passed)
        #expect(store.inspection?.checkItems.first?.status == .passed)
        #expect(changed.count == 1)
        #expect(store.busy.isEmpty)
        #expect(await work.calls == ["record c-1 passed"])
    }

    @Test("A failed write keeps the copy and says why")
    func failedWrite() async throws {
        let work = FakeInspectionWork(inspection: inspection([]))
        await work.set(inspection: .failure(APIError(message: "A check point marked not done needs a remark.", status: 400)))
        let shown = inspection([item("c-1", .pending)])
        let store = InspectionDetailStore(id: "i-1", work: work, inspection: shown)
        await store.record(try #require(shown.checkItems.first), status: .notDone)
        #expect(store.inspection == shown)
        #expect(store.notice == "A check point marked not done needs a remark.")
    }

    @Test("Submitting is refused locally while a check point needs something, and sends nothing")
    func localRefusal() async {
        let work = FakeInspectionWork(inspection: inspection([]))
        let store = InspectionDetailStore(
            id: "i-1", work: work,
            inspection: inspection([
                item("c-1", .passed, required: true),
                item("c-2", .failed),
            ]))
        let sent = await store.submit()
        #expect(!sent)
        #expect(store.notice == "2 check points still need attention before the inspection can be submitted.")
        #expect(await work.calls.isEmpty)
    }

    @Test("Missing photos are refused locally in the server's words")
    func missingPhotoRefusal() async {
        let work = FakeInspectionWork(inspection: inspection([]))
        let store = InspectionDetailStore(
            id: "i-1", work: work,
            inspection: inspection([
                item("c-1", .passed, required: true),
                item("c-2", .notApplicable, required: true),
                item("c-3", .failed, remarks: "Short", required: true),
            ]))
        await store.submit()
        #expect(
            store.notice == "Inspection INS-1 cannot be submitted: 2 check points need a photo. "
                + "Add at least one photo to each: Formwork / Check c-1; Formwork / Check c-3.")
        #expect(await work.calls.isEmpty)
    }

    @Test("Submitting sends the version the screen read")
    func submitsVersion() async {
        let work = FakeInspectionWork(inspection: inspection([item("c-1", .passed)], status: .completed, version: 4))
        let store = InspectionDetailStore(id: "i-1", work: work, inspection: inspection([item("c-1", .passed)], version: 3))
        let sent = await store.submit()
        #expect(sent)
        #expect(store.inspection?.status == .completed)
        #expect(await work.calls == ["submit 3"])
    }

    @Test("The server's refusal highlights the check points it named")
    func serverRefusal() async throws {
        let work = FakeInspectionWork(inspection: inspection([]))
        await work.set(
            submit: .failure(
                SubmissionRefusal(
                    message: "1 check point needs a photo.", checkItemIDs: ["c-2"],
                    rowReason: "The server has no photo for this check point."
                )))
        let shown = inspection([item("c-1", .passed), item("c-2", .passed)])
        let store = InspectionDetailStore(id: "i-1", work: work, inspection: shown)
        await store.submit()
        #expect(store.notice == "1 check point needs a photo.")
        #expect(store.refusalReason(for: shown.checkItems[0]) == nil)
        #expect(store.refusalReason(for: shown.checkItems[1]) == "The server has no photo for this check point.")
    }

    @Test("Access says yes until it is known, then follows the grants")
    func accessStore() async {
        let work = FakeInspectionWork(inspection: inspection([]))
        await work.set(
            access: .success(
                UserAccess(
                    employeeID: 8,
                    grants: ["inspections:read": ["ALL"]],
                    projectGrants: [14: ["inspections:edit": ["ASSIGNED_PROJECTS"]]]
                )))
        let store = AccessStore(loader: work)
        #expect(store.can("inspections", "create"))
        await store.load()
        #expect(store.can("inspections", "read"))
        #expect(!store.can("inspections", "create"))
        #expect(!store.can("inspections", "edit"))
        #expect(store.can("inspections", "edit", projectID: 14))
        #expect(store.employeeID == 8)
        store.clear()
        #expect(store.access == nil)
    }

    @Test("A session clears the module with the rest")
    func moduleClears() async {
        let work = FakeInspectionWork(inspection: inspection([]))
        await work.set(page: Page(items: [summary("a")], number: 0, hasMore: false, totalCount: nil), at: 0)
        let module = InspectionModule(work: work, ncrWork: work, people: work)
        await module.inspections.load()
        await module.access.load()
        #expect(!module.inspections.items.isEmpty)
        module.clear()
        #expect(module.inspections.items.isEmpty)
        #expect(module.access.access == nil)
    }
}

@Suite("NCR lifecycle")
@MainActor
struct NcrLifecycleTests {

    private func ncr(_ status: NcrStatus, type: NcrType = .quality) -> Ncr {
        Ncr(id: "n-1", number: "NCR-1", title: "Cover short", status: status, type: type)
    }

    @Test(
        "Each status offers what the lifecycle allows to someone holding every permission",
        arguments: [
            (NcrStatus.open, [NcrSteps.Kind.assign]),
            (.assigned, [.completeCorrectiveAction]),
            (.correctiveActionComplete, [.verify, .reject]),
            (.verified, [.close, .reopen]),
            (.closed, [.reopen]),
            (.rejected, [.assign]),
            (.reopened, [.assign]),
        ])
    func offersByStatus(status: NcrStatus, expected: [NcrSteps.Kind]) {
        #expect(NcrSteps.offered(for: ncr(status), can: { _, _ in true }) == expected)
    }

    @Test("Sign-off needs the permission for the NCR's type")
    func signOffByType() {
        let qualityOnly: (String, String) -> Bool = { _, action in action == "sign-off-quality" }
        #expect(NcrSteps.offered(for: ncr(.correctiveActionComplete), can: qualityOnly) == [.verify, .reject])
        #expect(NcrSteps.offered(for: ncr(.correctiveActionComplete, type: .safety), can: qualityOnly).isEmpty)
    }

    @Test("A step replaces the NCR shown, and a refusal shows the server's sentence")
    func takesSteps() async {
        let work = FakeInspectionWork(inspection: inspection([]))
        await work.set(ncr: .success(ncr(.verified)))
        let store = NcrDetailStore(id: "n-1", work: work, ncr: ncr(.correctiveActionComplete))
        #expect(await store.take(.verify(remarks: "Re-poured")))
        #expect(store.ncr?.status == .verified)

        await work.set(ncr: .failure(APIError(message: "NCR-1 is verified and cannot move to assigned.", status: 400)))
        #expect(!(await store.take(.assign(siteEngineerID: 4, targetDate: nil))))
        #expect(store.ncr?.status == .verified)
        #expect(store.notice == "NCR-1 is verified and cannot move to assigned.")
        #expect(await work.calls == ["verify", "assign 4"])
    }

    @Test("An NCR is overdue only while open past its target")
    func overdue() {
        let today = CalendarDay(year: 2026, month: 9, day: 10)
        let late = Ncr(id: "n", number: "", title: "", status: .assigned, targetDate: CalendarDay(year: 2026, month: 9, day: 9))
        let closed = Ncr(id: "n", number: "", title: "", status: .closed, targetDate: CalendarDay(year: 2026, month: 9, day: 9))
        #expect(late.isOverdue(today: today))
        #expect(!closed.isOverdue(today: today))
    }

    @Test("An NCR draft needs a title and a description")
    func draftProblems() {
        #expect(Set(NcrDraft(inspectionID: "i").problems.keys) == ["title", "description"])
        #expect(NcrDraft(inspectionID: "i", title: "A", description: "B").problems.isEmpty)
    }
}
