import Foundation
import OpenAPIRuntime
import EchnoAPI

/// Non-conformance reports: the list, one NCR, raising one, and each step of
/// its lifecycle.
///
/// Every step answers the NCR, which the screen shows in place of its copy.
/// A move the lifecycle does not allow is refused with 400 and a sentence
/// naming what is allowed, which is shown as the server wrote it.
public actor NcrService {

    public static let defaultPageSize = 20

    private let client: any NcrEndpoint

    package init(client: any NcrEndpoint) {
        self.client = client
    }

    /// One page of NCRs matching `filter`, newest first.
    public func ncrs(page: Int, size: Int = NcrService.defaultPageSize, filter: NcrFilter = NcrFilter()) async throws -> Page<Ncr> {
        typealias Query = Operations.NcrController_list.Input.Query
        let output: Operations.NcrController_list.Output
        do {
            output = try await client.NcrController_list(
                .init(
                    query: Query(
                        inspectionId: filter.inspectionID,
                        status: filter.status.flatMap { Query.statusPayload(rawValue: $0.rawValue) },
                        open: filter.openOnly ? true : nil,
                        search: filter.trimmedSearch,
                        pageable: .init(page: Int32(clamping: page), size: Int32(clamping: max(1, size)))
                    )
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.listFailure
        switch output {
        case .ok(let response):
            return try Page(try await ResponseBody.decode(try response.body.any, as: Components.Schemas.PageNcrDto.self))
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// One NCR.
    public func ncr(_ id: String) async throws -> Ncr {
        let output: Operations.NcrController_get.Output
        do {
            output = try await client.NcrController_get(.init(path: .init(id: id)))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.readFailure
        switch output {
        case .ok(let response): return try await Self.ncr(try response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// Raises an NCR against an inspection, and a defect on it when given.
    public func create(_ draft: NcrDraft) async throws -> Ncr {
        typealias Request = Components.Schemas.CreateNcrRequest
        let output: Operations.NcrController_create.Output
        do {
            output = try await client.NcrController_create(
                .init(
                    body: .json(
                        Request(
                            defectId: draft.defectID,
                            description: draft.description.trimmingCharacters(in: .whitespacesAndNewlines),
                            inspectionId: draft.inspectionID,
                            severity: draft.severity.flatMap { Request.severityPayload(rawValue: $0.rawValue) },
                            siteEngineerId: draft.siteEngineerID,
                            targetDate: draft.targetDate?.wireValue,
                            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        ))))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.createFailure
        switch output {
        case .created(let response): return try await Self.ncr(try response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// Gives the NCR to a site engineer, who owns the corrective work.
    public func assign(_ id: String, to siteEngineerID: Int64, targetDate: CalendarDay?) async throws -> Ncr {
        let output: Operations.NcrController_assign.Output
        do {
            output = try await client.NcrController_assign(
                .init(
                    path: .init(id: id),
                    body: .json(.init(siteEngineerId: siteEngineerID, targetDate: targetDate?.wireValue))
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.actionFailure
        switch output {
        case .ok(let response): return try await Self.ncr(try response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// Reports the corrective work done, with what was done.
    public func completeCorrectiveAction(_ id: String, remarks: String) async throws -> Ncr {
        let output: Operations.NcrController_markCorrectiveActionComplete.Output
        do {
            output = try await client.NcrController_markCorrectiveActionComplete(
                .init(
                    path: .init(id: id),
                    body: .json(.init(remarks: Self.remarks(remarks)))
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.actionFailure
        switch output {
        case .ok(let response): return try await Self.ncr(try response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// Accepts the corrective work on re-inspection.
    public func verify(_ id: String, remarks: String) async throws -> Ncr {
        let output: Operations.NcrController_verify.Output
        do {
            output = try await client.NcrController_verify(
                .init(
                    path: .init(id: id),
                    body: .json(.init(remarks: Self.remarks(remarks)))
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.actionFailure
        switch output {
        case .ok(let response): return try await Self.ncr(try response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// Sends the corrective work back as not acceptable, saying why.
    public func reject(_ id: String, remarks: String) async throws -> Ncr {
        let output: Operations.NcrController_reject.Output
        do {
            output = try await client.NcrController_reject(
                .init(
                    path: .init(id: id),
                    body: .json(.init(remarks: Self.remarks(remarks)))
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.actionFailure
        switch output {
        case .ok(let response): return try await Self.ncr(try response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// Reopens a verified or closed NCR: the same non-conformance came back.
    public func reopen(_ id: String, remarks: String) async throws -> Ncr {
        let output: Operations.NcrController_reopen.Output
        do {
            output = try await client.NcrController_reopen(
                .init(
                    path: .init(id: id),
                    body: .json(.init(remarks: Self.remarks(remarks)))
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.actionFailure
        switch output {
        case .ok(let response): return try await Self.ncr(try response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// Closes a verified NCR.
    public func close(_ id: String) async throws -> Ncr {
        let output: Operations.NcrController_close.Output
        do {
            output = try await client.NcrController_close(
                .init(
                    path: .init(id: id)
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.actionFailure
        switch output {
        case .ok(let response): return try await Self.ncr(try response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// The NCR's history, newest first, one page at a time.
    public func history(ncr id: String, page: Int) async throws -> Page<InspectionEvent> {
        let output: Operations.InspectionEventController_ncrTimeline.Output
        do {
            output = try await client.InspectionEventController_ncrTimeline(
                .init(
                    path: .init(id: id),
                    query: .init(pageable: .init(page: Int32(clamping: page), size: 30))
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.readFailure
        switch output {
        case .ok(let response):
            return Page(try await ResponseBody.decode(try response.body.any, as: Components.Schemas.PageInspectionEventDto.self))
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// The punch list as a PDF: the open NCRs, for one inspection when given.
    public func punchList(inspection inspectionID: String? = nil) async throws -> Data {
        let output: Operations.NcrController_downloadPunchList.Output
        do {
            output = try await client.NcrController_downloadPunchList(.init(query: .init(inspectionId: inspectionID)))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.readFailure
        switch output {
        case .ok(let response): return try await InspectionService.document(try response.body.any)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// A remark as sent: trimmed, and left out when blank.
    private static func remarks(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func ncr(_ body: HTTPBody) async throws -> Ncr {
        try Ncr(try await ResponseBody.decode(body, as: Components.Schemas.NcrDto.self))
    }

    private static let listFailure = ResponseFailure(
        "ncrs",
        messages: [
            403: "Your account does not have access to this organization's NCRs."
        ])
    private static let readFailure = ResponseFailure(
        "ncr",
        messages: [
            403: "Your account does not have access to this NCR.",
            404: "This NCR no longer exists.",
        ])
    private static let createFailure = ResponseFailure(
        "create ncr",
        messages: [
            403: "Your account cannot raise NCRs."
        ], showsDetail: [400, 422])
    private static let actionFailure = ResponseFailure(
        "ncr action",
        messages: [
            403: "Your account cannot take this step on this NCR.",
            404: "This NCR no longer exists.",
        ], showsDetail: [400, 409, 422])
}

/// What the user may do, and the employees a picker offers.
public actor AccessService {

    private let client: any AccessEndpoint

    package init(client: any AccessEndpoint) {
        self.client = client
    }

    /// What the signed-in user may do in the selected organization.
    public func currentAccess() async throws -> UserAccess {
        let output: Operations.CurrentUserAccessController_getCurrentUserAccess.Output
        do {
            output = try await client.CurrentUserAccessController_getCurrentUserAccess(.init())
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.accessFailure
        switch output {
        case .ok(let response):
            return UserAccess(
                try await ResponseBody.decode(
                    try response.body.any,
                    as: Components.Schemas.CurrentUserAccessDto.self
                ))
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// Employees whose name matches `search`, for a picker. A blank search
    /// lists the first `limit`.
    public func employees(matching search: String = "", limit: Int = 50) async throws -> [EmployeeOption] {
        let trimmed = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let output: Operations.EmployeeController_lookupEmployees.Output
        do {
            output = try await client.EmployeeController_lookupEmployees(
                .init(
                    query: .init(search: trimmed.isEmpty ? nil : trimmed, limit: Int32(clamping: limit))
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.employeeFailure
        switch output {
        case .ok(let response):
            let rows = try await ResponseBody.decode(
                try response.body.any,
                as: [Components.Schemas.EmployeeLookupDto].self
            )
            return rows.compactMap(EmployeeOption.init)
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .unprocessableContent(let response): throw await failure.error(422, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    private static let accessFailure = ResponseFailure("current user access")
    private static let employeeFailure = ResponseFailure(
        "employee lookup",
        messages: [
            403: "Your account cannot list this organization's employees."
        ])
}
