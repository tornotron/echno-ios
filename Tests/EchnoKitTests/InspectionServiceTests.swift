import Foundation
import OpenAPIRuntime
import Testing
@testable import EchnoKit
import EchnoAPI

// MARK: - Fixtures

/// Encodes `value` as the backend sends a body: raw bytes under `*/*`.
private func body<T: Encodable>(_ value: T) -> HTTPBody {
    HTTPBody(try! JSONEncoder.echno.encode(value))
}

enum InspectionFixtures {
    static func checkItem(
        _ id: String,
        status: Components.Schemas.InspectionCheckItemDto.statusPayload = .pending,
        category: String = "Formwork",
        remarks: String? = nil,
        photosRequired: Bool = false,
        photos: [String] = []
    ) -> Components.Schemas.InspectionCheckItemDto {
        .init(
            category: category,
            checkPoint: "Check \(id)",
            id: id,
            photoUrls: photos.map { "https://files.example.invalid/\($0)" },
            photos: photos,
            photosRequired: photosRequired,
            remarks: remarks,
            status: status
        )
    }

    static func inspection(
        id: String = "i-1",
        status: Components.Schemas.InspectionDto.statusPayload = .in_hyphen_progress,
        version: Int64 = 3,
        items: [Components.Schemas.InspectionCheckItemDto] = [checkItem("c-1")],
        defects: [Components.Schemas.InspectionDefectDto] = []
    ) -> Components.Schemas.InspectionDto {
        .init(
            actualStartTime: Date(timeIntervalSince1970: 1_756_000_000),
            attendees: ["Priya Nair"],
            category: .qa_hyphen_qc,
            checkItems: items,
            defects: defects,
            id: id,
            inspectionNumber: "INS-0042",
            inspectorId: 8,
            inspectorName: "Ravi Kumar",
            location: "Block C",
            projectId: 14,
            projectName: "Tower B",
            scheduledDate: "2026-08-25",
            status: status,
            title: "Slab pour",
            tradeId: "t-9",
            _type: .quality,
            version: version
        )
    }

    static func summary(_ id: String) -> Components.Schemas.InspectionSummaryDto {
        .init(
            defectsFound: 1,
            failedCheckPoints: 1,
            id: id,
            inspectionNumber: "INS-\(id)",
            passedCheckPoints: 3,
            projectName: "Tower B",
            scheduledDate: "2026-08-25",
            status: .scheduled,
            title: "Inspection \(id)",
            totalCheckPoints: 5,
            _type: .safety
        )
    }
}

/// Answers the inspection operations from closures and keeps what each was
/// asked. An operation with no closure fails the test that reaches it.
final class StubInspectionEndpoint: InspectionEndpoint, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [String] = []
    private var _listQueries: [Operations.InspectionController_listSummaries.Input.Query] = []
    private var _recordBodies: [Components.Schemas.RecordCheckItemRequest] = []
    private var _updateBodies: [Components.Schemas.UpdateInspectionRequest] = []
    private var _photoKeys: [[String]] = []
    private var _presigned: [[Components.Schemas.UploadRequest]] = []

    var list: (@Sendable () -> Operations.InspectionController_listSummaries.Output)?
    var get: (@Sendable () -> Operations.InspectionController_get.Output)?
    var update: (@Sendable () -> Operations.InspectionController_update.Output)?
    var recordCheckItem: (@Sendable () -> Operations.InspectionController_recordCheckItem.Output)?
    var presign: (@Sendable () -> Operations.InspectionController_presignPhotos.Output)?
    var addPhotos: (@Sendable () -> Operations.InspectionController_addCheckItemPhotos.Output)?
    var create: (@Sendable () -> Operations.InspectionController_create.Output)?

    var calls: [String] { lock.withLock { _calls } }
    var listQueries: [Operations.InspectionController_listSummaries.Input.Query] { lock.withLock { _listQueries } }
    var recordBodies: [Components.Schemas.RecordCheckItemRequest] { lock.withLock { _recordBodies } }
    var updateBodies: [Components.Schemas.UpdateInspectionRequest] { lock.withLock { _updateBodies } }
    var photoKeys: [[String]] { lock.withLock { _photoKeys } }
    var presigned: [[Components.Schemas.UploadRequest]] { lock.withLock { _presigned } }

    private func note(_ call: String) { lock.withLock { _calls.append(call) } }

    /// Runs a configured answer, or fails the test that reached an operation
    /// it set no answer for.
    private func answer<T>(_ closure: (@Sendable () -> T)?) throws -> T {
        guard let closure else { throw APIError(message: "no stubbed answer", status: 0) }
        return closure()
    }

    func InspectionController_listSummaries(_ input: Operations.InspectionController_listSummaries.Input) async throws
        -> Operations.InspectionController_listSummaries.Output
    {
        note("list")
        lock.withLock { _listQueries.append(input.query) }
        return try answer(list)
    }

    func InspectionController_get(_ input: Operations.InspectionController_get.Input) async throws
        -> Operations.InspectionController_get.Output
    {
        note("get")
        return try answer(get)
    }

    func InspectionController_create(_ input: Operations.InspectionController_create.Input) async throws
        -> Operations.InspectionController_create.Output
    {
        note("create")
        return try answer(create)
    }

    func InspectionController_update(_ input: Operations.InspectionController_update.Input) async throws
        -> Operations.InspectionController_update.Output
    {
        note("update")
        if case .json(let request) = input.body { lock.withLock { _updateBodies.append(request) } }
        return try answer(update)
    }

    func InspectionController_recordCheckItem(_ input: Operations.InspectionController_recordCheckItem.Input) async throws
        -> Operations.InspectionController_recordCheckItem.Output
    {
        note("record \(input.path.itemId)")
        if case .json(let request) = input.body { lock.withLock { _recordBodies.append(request) } }
        return try answer(recordCheckItem)
    }

    func InspectionController_presignPhotos(_ input: Operations.InspectionController_presignPhotos.Input) async throws
        -> Operations.InspectionController_presignPhotos.Output
    {
        note("presign")
        if case .json(let request) = input.body { lock.withLock { _presigned.append(request) } }
        return try answer(presign)
    }

    func InspectionController_addCheckItemPhotos(_ input: Operations.InspectionController_addCheckItemPhotos.Input) async throws
        -> Operations.InspectionController_addCheckItemPhotos.Output
    {
        note("add photos \(input.path.itemId)")
        if case .json(let request) = input.body { lock.withLock { _photoKeys.append(request.keys) } }
        return try answer(addPhotos)
    }

    func InspectionController_removeCheckItemPhoto(_ input: Operations.InspectionController_removeCheckItemPhoto.Input) async throws
        -> Operations.InspectionController_removeCheckItemPhoto.Output
    {
        note("remove photo \(input.query.key)")
        return .ok(.init(body: .any(body(InspectionFixtures.inspection()))))
    }

    func InspectionController_readEvidence(_ input: Operations.InspectionController_readEvidence.Input) async throws
        -> Operations.InspectionController_readEvidence.Output
    {
        note("evidence")
        return .ok(
            .init(
                body: .any(HTTPBody(#"[{"id":5,"fileName":"Cube test.pdf","url":"https://files.example.invalid/5"},{"fileName":"no id"}]"#))
            ))
    }

    func InspectionController_downloadReport(_ input: Operations.InspectionController_downloadReport.Input) async throws
        -> Operations.InspectionController_downloadReport.Output
    {
        note("report")
        return .ok(.init(body: .any(HTTPBody(reportBody))))
    }

    var reportBody = "%PDF-1.7 report"

    func InspectionEventController_inspectionTimeline(_ input: Operations.InspectionEventController_inspectionTimeline.Input) async throws
        -> Operations.InspectionEventController_inspectionTimeline.Output
    {
        note("history \(input.query.pageable.page ?? -1)")
        return .ok(
            .init(
                body: .any(
                    HTTPBody(
                        #"{"content":[{"id":"e1","eventType":"check_item.result.recorded","actorType":"USER","occurredAt":"2026-09-01T10:00:00Z"},{"id":"e2","eventType":"widget.spun","actorType":"AI","note":" Auto "}],"last":true,"number":0}"#
                    ))))
    }

    func InspectionController_addDefectPhotos(_ input: Operations.InspectionController_addDefectPhotos.Input) async throws
        -> Operations.InspectionController_addDefectPhotos.Output
    {
        note("add defect photos \(input.path.defectId)")
        return .ok(.init(body: .any(body(InspectionFixtures.inspection()))))
    }
}

/// Keeps every upload instead of making it.
final class RecordingUploader: PhotoUploading, @unchecked Sendable {
    private let lock = NSLock()
    private var _uploads: [(URL, Int, String)] = []
    let failure: APIError?

    init(failure: APIError? = nil) { self.failure = failure }

    var uploads: [(URL, Int, String)] { lock.withLock { _uploads } }

    func upload(_ data: Data, to url: URL, contentType: String) async throws {
        if let failure { throw failure }
        lock.withLock { _uploads.append((url, data.count, contentType)) }
    }
}

// MARK: - Mapping

@Suite("Inspection mapping")
struct InspectionMappingTests {

    @Test("A list row maps its identity, state and counts")
    func mapsASummary() throws {
        let row = try InspectionSummary(InspectionFixtures.summary("a"))
        #expect(row.id == "a")
        #expect(row.status == .scheduled)
        #expect(row.type == .safety)
        #expect(row.scheduledDate == CalendarDay(year: 2026, month: 8, day: 25))
        #expect(row.compliance == 75)
    }

    @Test("A row with no status fails by name")
    func missingStatusFails() {
        var dto = InspectionFixtures.summary("a")
        dto.status = nil
        #expect(throws: MappingError.missing(field: "status", in: "InspectionSummaryDto")) {
            try InspectionSummary(dto)
        }
    }

    @Test("An inspection maps its checklist, photos paired with their addresses")
    func mapsAnInspection() throws {
        let dto = InspectionFixtures.inspection(items: [
            InspectionFixtures.checkItem("c-1", status: .passed, photos: ["k1", "k2"]),
            InspectionFixtures.checkItem("c-2", status: .failed, category: "Rebar", remarks: "Cover short"),
        ])
        let inspection = try Inspection(dto)
        #expect(inspection.version == 3)
        #expect(inspection.checkItems.map(\.id) == ["c-1", "c-2"])
        #expect(inspection.checkItems[0].photos.map(\.key) == ["k1", "k2"])
        #expect(inspection.checkItems[0].photos[1].url?.absoluteString == "https://files.example.invalid/k2")
        #expect(inspection.sections.map(\.name) == ["Formwork", "Rebar"])
        #expect(inspection.compliance == 50)
    }

    @Test("A check point with no section is filed under General")
    func unnamedSectionIsGeneral() throws {
        let inspection = try Inspection(InspectionFixtures.inspection(items: [InspectionFixtures.checkItem("c-1", category: " ")]))
        #expect(inspection.sections.map(\.name) == ["General"])
    }

    @Test("A blank photo key is dropped without shifting the addresses of the rest")
    func blankKeysKeepPairs() {
        let photos = Inspection.Photo.pair(keys: ["", "k2"], urls: ["u1", "u2"])
        #expect(photos.map(\.key) == ["k2"])
        #expect(photos.first?.url?.absoluteString == "u2")
    }

    @Test(
        "The verdict follows echno-web's rule",
        arguments: [
            (100, 0, InspectionResult.passed),
            (95, 0, .passed),
            (94, 0, .passedWithRemarks),
            (80, 0, .passedWithRemarks),
            (79, 0, .failed),
            (100, 1, .failed),
        ])
    func verdict(percentage: Int, critical: Int, expected: InspectionResult) {
        #expect(InspectionResult.from(compliance: percentage, criticalDefects: critical) == expected)
    }

    @Test("Each check point says what stops a submission")
    func checkPointProblems() {
        func item(_ status: CheckItemStatus, remarks: String? = nil, required: Bool = false, photos: Int = 0) -> Inspection.CheckItem {
            Inspection.CheckItem(
                id: "c", category: "A", checkPoint: "B", status: status, remarks: remarks,
                photosRequired: required, photos: (0..<photos).map { .init(key: "k\($0)", url: nil) }
            )
        }
        #expect(item(.pending).problem != nil)
        #expect(item(.failed).problem != nil)
        #expect(item(.failed, remarks: "Short cover").problem == nil)
        #expect(item(.notDone, remarks: "  ").problem != nil)
        #expect(item(.passed, required: true).isMissingRequiredPhoto)
        #expect(item(.passed, required: true, photos: 1).problem == nil)
        // Nothing was checked, so there is nothing to photograph.
        #expect(item(.notApplicable, required: true).problem == nil)
    }

    @Test("A calendar day reads the backend's form and nothing else")
    func calendarDay() {
        #expect(CalendarDay("2026-02-07")?.wireValue == "2026-02-07")
        #expect(CalendarDay("2026-13-01") == nil)
        #expect(CalendarDay("07/02/2026") == nil)
        #expect(CalendarDay(nil) == nil)
    }

    @Test(
        "Each vocabulary matches the document's enum",
        arguments: [
            ("status", "InspectionSummaryDto", InspectionStatus.allCases.map(\.rawValue)),
            ("result", "InspectionSummaryDto", InspectionResult.allCases.map(\.rawValue)),
            ("type", "InspectionSummaryDto", InspectionType.allCases.map(\.rawValue)),
            ("category", "InspectionSummaryDto", InspectionCategory.allCases.map(\.rawValue)),
            ("status", "InspectionCheckItemDto", CheckItemStatus.allCases.map(\.rawValue)),
            ("severity", "InspectionDefectDto", DefectSeverity.allCases.map(\.rawValue)),
            ("status", "InspectionDefectDto", DefectStatus.allCases.map(\.rawValue)),
            ("status", "NcrDto", NcrStatus.allCases.map(\.rawValue)),
            ("type", "NcrDto", NcrType.allCases.map(\.rawValue)),
        ])
    func vocabularyMatches(property: String, schema: String, ours: [String]) throws {
        let document = try OpenAPIDocumentFixture.load()
        let theirs = try #require(document.enumValues(ofProperty: property, inSchema: schema))
        #expect(Set(theirs) == Set(ours))
    }

    @Test(
        "Each inspection operation the app calls is the mobile one, pinned to its path",
        arguments: [
            ("InspectionController_listSummaries", "/api/v1/inspections/summary"),
            ("InspectionController_get", "/api/v1/inspections/{id}"),
            ("InspectionController_update", "/api/v1/inspections/{id}"),
            ("InspectionController_recordCheckItem", "/api/v1/inspections/{id}/check-items/{itemId}"),
            ("InspectionController_presignPhotos", "/api/v1/inspections/{id}/photos/presign"),
            ("InspectionController_addCheckItemPhotos", "/api/v1/inspections/{id}/check-items/{itemId}/photos"),
            ("NcrController_list", "/api/v1/ncrs"),
            ("NcrController_verify", "/api/v1/ncrs/{id}/verify"),
            ("CurrentUserAccessController_getCurrentUserAccess", "/api/v1/access/current-user-access"),
            ("EmployeeController_lookupEmployees", "/api/v1/employee/lookup"),
        ])
    func operationsArePinned(operationID: String, path: String) throws {
        let document = try OpenAPIDocumentFixture.load()
        #expect(document.path(forOperation: operationID) == path)
    }
}

// MARK: - Service

@Suite("Inspection service")
struct InspectionServiceTests {

    @Test("A page is asked for with the filter, and blank search left out")
    func sendsTheFilter() async throws {
        let endpoint = StubInspectionEndpoint()
        endpoint.list = {
            .ok(
                .init(
                    body: .any(
                        body(
                            Components.Schemas.PageInspectionSummaryDto(
                                content: [InspectionFixtures.summary("a")], last: false, number: 0, totalElements: 7
                            )))))
        }
        let service = InspectionService(client: endpoint, uploader: RecordingUploader())
        let page = try await service.inspections(
            page: 2, size: 15,
            filter: InspectionFilter(
                status: .inProgress, category: .qaQc, search: "  slab ", from: CalendarDay(year: 2026, month: 8, day: 1)
            ))
        #expect(page.items.map(\.id) == ["a"])
        #expect(page.hasMore)
        let query = try #require(endpoint.listQueries.first)
        #expect(query.pageable.page == 2)
        #expect(query.pageable.size == 15)
        #expect(query.status?.rawValue == "in-progress")
        #expect(query.category?.rawValue == "qa-qc")
        #expect(query.search == "slab")
        #expect(query.from == "2026-08-01")
        #expect(query.to == nil)

        _ = try await service.inspections(page: 0, filter: InspectionFilter(search: "   "))
        #expect(endpoint.listQueries.last?.search == nil)
    }

    @Test("Recording sends the one check point's answer, without a version")
    func recordsOneCheckPoint() async throws {
        let endpoint = StubInspectionEndpoint()
        endpoint.recordCheckItem = {
            .ok(.init(body: .any(body(InspectionFixtures.inspection(items: [InspectionFixtures.checkItem("c-1", status: .failed)])))))
        }
        let service = InspectionService(client: endpoint, uploader: RecordingUploader())
        let inspection = try await service.record(inspection: "i-1", item: "c-1", status: .failed, remarks: "Cover short")
        #expect(inspection.checkItems.first?.status == .failed)
        let sent = try #require(endpoint.recordBodies.first)
        #expect(sent.status?.rawValue == "failed")
        #expect(sent.remarks == "Cover short")
        #expect(sent.measurement == nil)
        #expect(sent.version == nil)
    }

    @Test("A refused answer shows the server's own sentence")
    func recordRefusalShowsDetail() async throws {
        let endpoint = StubInspectionEndpoint()
        endpoint.recordCheckItem = {
            .badRequest(.init(body: .any(HTTPBody(#"{"title":"Bad Request","detail":"A check point marked not done needs a remark."}"#))))
        }
        let service = InspectionService(client: endpoint, uploader: RecordingUploader())
        let error = await #expect(throws: APIError.self) {
            _ = try await service.record(inspection: "i-1", item: "c-1", status: .notDone)
        }
        #expect(error?.message == "A check point marked not done needs a remark.")
        #expect(error?.status == 400)
    }

    @Test("Photos are presigned, uploaded, then attached by key")
    func addsPhotos() async throws {
        let endpoint = StubInspectionEndpoint()
        endpoint.presign = {
            .ok(
                .init(
                    body: .any(
                        body([
                            Components.Schemas.PresignedUpload(contentType: "image/jpeg", key: "k1", url: "https://up.example.invalid/1"),
                            Components.Schemas.PresignedUpload(contentType: "image/jpeg", key: "k2", url: "https://up.example.invalid/2"),
                        ]))))
        }
        endpoint.addPhotos = {
            .ok(
                .init(
                    body: .any(
                        body(
                            InspectionFixtures.inspection(items: [
                                InspectionFixtures.checkItem("c-1", photos: ["k1", "k2"])
                            ])))))
        }
        let uploader = RecordingUploader()
        let service = InspectionService(client: endpoint, uploader: uploader)
        let photos = [PhotoUpload(data: Data(count: 10), filename: "a.jpg"), PhotoUpload(data: Data(count: 20), filename: "b.jpg")]
        let inspection = try await service.addPhotos(photos, inspection: "i-1", item: "c-1")
        #expect(endpoint.presigned.first?.map(\.fileSize) == [10, 20])
        #expect(uploader.uploads.map(\.0.absoluteString) == ["https://up.example.invalid/1", "https://up.example.invalid/2"])
        #expect(endpoint.photoKeys == [["k1", "k2"]])
        #expect(endpoint.calls == ["presign", "add photos c-1"])
        #expect(inspection.checkItems.first?.photos.count == 2)
    }

    @Test("A failed upload attaches nothing")
    func failedUploadAttachesNothing() async throws {
        let endpoint = StubInspectionEndpoint()
        endpoint.presign = {
            .ok(.init(body: .any(body([Components.Schemas.PresignedUpload(key: "k1", url: "https://up.example.invalid/1")]))))
        }
        let service = InspectionService(client: endpoint, uploader: RecordingUploader(failure: APIError(message: "x", status: 403)))
        await #expect(throws: APIError.self) {
            _ = try await service.addPhotos([PhotoUpload(data: Data(count: 1), filename: "a.jpg")], inspection: "i-1", item: "c-1")
        }
        #expect(endpoint.calls == ["presign"])
    }

    @Test("Submitting sends the stored inspection back concluded, with the version the screen read")
    func submitsTheStoredCopy() async throws {
        let stored = InspectionFixtures.inspection(
            version: 5,
            items: [
                InspectionFixtures.checkItem("c-1", status: .passed, photosRequired: true, photos: ["k1"]),
                InspectionFixtures.checkItem("c-2", status: .passed),
                InspectionFixtures.checkItem("c-3", status: .not_hyphen_applicable),
            ], defects: [.init(correctiveAction: "Re-pour", description: "Honeycombing", id: "d-1", photos: ["dk"], severity: .major)])
        let endpoint = StubInspectionEndpoint()
        endpoint.get = { .ok(.init(body: .any(body(stored)))) }
        endpoint.update = { .ok(.init(body: .any(body(InspectionFixtures.inspection(status: .completed, version: 6))))) }
        let service = InspectionService(client: endpoint, uploader: RecordingUploader())

        let submitted = try await service.submit("i-1", version: 4)
        #expect(submitted.status == .completed)
        #expect(endpoint.calls == ["get", "update"])
        let sent = try #require(endpoint.updateBodies.first)
        #expect(sent.status == .completed)
        #expect(sent.result == .passed)
        // The screen's version, not the fresh one: a copy changed since is
        // refused rather than overwritten.
        #expect(sent.version == 4)
        #expect(sent.checkItems?.map(\.checkPoint) == ["Check c-1", "Check c-2", "Check c-3"])
        #expect(sent.checkItems?.first?.photos == ["k1"])
        #expect(sent.checkItems?.first?.photosRequired == true)
        #expect(sent.defects?.first?.photos == ["dk"])
        #expect(sent.inspectorId == 8)
        #expect(sent.projectId == 14)
        #expect(sent.tradeId == "t-9")
        #expect(sent.attendees == ["Priya Nair"])
    }

    @Test("A critical defect fails the submission whatever the score")
    func criticalDefectFails() throws {
        let stored = InspectionFixtures.inspection(
            items: [InspectionFixtures.checkItem("c-1", status: .passed)],
            defects: [.init(correctiveAction: "x", description: "y", id: "d", severity: .critical)]
        )
        let request = try InspectionService.submission(from: stored, version: 1)
        #expect(request.result == .failed)
    }

    @Test("A refusal for missing photos names the check points")
    func refusalNamesCheckPoints() async throws {
        let endpoint = StubInspectionEndpoint()
        endpoint.get = { .ok(.init(body: .any(body(InspectionFixtures.inspection())))) }
        endpoint.update = {
            .unprocessableContent(
                .init(
                    body: .any(
                        HTTPBody(
                            """
                            {"title":"Required Photos Missing","detail":"2 check points need a photo before INS-0042 can be submitted.",
                             "missingPhotoItems":[{"index":0,"id":"c-1","category":"A","checkPoint":"B"},{"index":3,"id":null}]}
                            """))))
        }
        let service = InspectionService(client: endpoint, uploader: RecordingUploader())
        let refusal = await #expect(throws: SubmissionRefusal.self) {
            _ = try await service.submit("i-1", version: 3)
        }
        #expect(refusal?.message == "2 check points need a photo before INS-0042 can be submitted.")
        #expect(refusal?.checkItemIDs == ["c-1"])
        #expect(refusal?.checkItemIndexes == [0, 3])
        #expect(refusal?.rowReason == "The server has no photo for this check point.")
    }

    @Test("An unanswered checklist is refused the same way")
    func unansweredRefusal() {
        let data = Data(#"{"detail":"1 check point has no outcome.","unansweredItems":[{"index":2,"id":"c-9"}]}"#.utf8)
        let refusal = InspectionService.refusal(in: data)
        #expect(refusal?.checkItemIDs == ["c-9"])
        #expect(refusal?.rowReason == "The server has no outcome for this check point.")
    }

    @Test("A stale copy is refused with the server's sentence")
    func staleCopy() async throws {
        let endpoint = StubInspectionEndpoint()
        endpoint.get = { .ok(.init(body: .any(body(InspectionFixtures.inspection())))) }
        endpoint.update = {
            .conflict(.init(body: .any(HTTPBody(#"{"title":"Inspection Changed","detail":"INS-0042 was changed by someone else."}"#))))
        }
        let service = InspectionService(client: endpoint, uploader: RecordingUploader())
        let error = await #expect(throws: APIError.self) { _ = try await service.submit("i-1", version: 2) }
        #expect(error?.status == 409)
        #expect(error?.message == "INS-0042 was changed by someone else.")
    }

    @Test("A new inspection is sent with its checklist, blanks dropped")
    func createRequest() throws {
        var draft = InspectionDraft(
            title: "  Slab pour ", type: .structural, projectID: 14,
            scheduledDate: CalendarDay(year: 2026, month: 9, day: 3), inspectorID: 8)
        draft.checkPoints = [
            .init(category: "", checkPoint: " Cover blocks ", photosRequired: true),
            .init(category: "Rebar", checkPoint: "  "),
        ]
        let request = try InspectionService.request(from: draft)
        #expect(request.title == "Slab pour")
        #expect(request._type == .structural)
        #expect(request.scheduledDate == "2026-09-03")
        #expect(request.location == nil)
        #expect(request.checkItems?.count == 1)
        #expect(request.checkItems?.first?.category == "General")
        #expect(request.checkItems?.first?.checkPoint == "Cover blocks")
        #expect(request.checkItems?.first?.photosRequired == true)
    }

    @Test("History reads each event, in words, and a new kind from its name")
    func history() async throws {
        let service = InspectionService(client: StubInspectionEndpoint(), uploader: RecordingUploader())
        let page = try await service.history(inspection: "i-1", page: 0)
        #expect(page.items.map(\.summary) == ["Check point recorded", "Widget spun"])
        #expect(page.items[1].actorLabel == "By Echno AI")
        #expect(page.items[1].note == "Auto")
        #expect(page.items[0].occurredAt != nil)
        #expect(!page.hasMore)
    }

    @Test("Evidence lists the files that have an id")
    func evidence() async throws {
        let service = InspectionService(client: StubInspectionEndpoint(), uploader: RecordingUploader())
        let files = try await service.evidence(inspection: "i-1")
        #expect(files.map(\.name) == ["Cube test.pdf"])
    }

    @Test("The report is offered only when it is a PDF")
    func report() async throws {
        let endpoint = StubInspectionEndpoint()
        let service = InspectionService(client: endpoint, uploader: RecordingUploader())
        #expect(try await service.report(inspection: "i-1").starts(with: Data("%PDF".utf8)))
        endpoint.reportBody = "<html>502</html>"
        await #expect(throws: APIError.self) { _ = try await service.report(inspection: "i-1") }
    }

    @Test("A draft says what is missing")
    func draftProblems() {
        let draft = InspectionDraft()
        #expect(Set(draft.problems.keys) == [.title, .project, .inspector])
        let ready = InspectionDraft(title: "A", projectID: 1, inspectorID: 2)
        #expect(ready.problems.isEmpty)
    }
}
