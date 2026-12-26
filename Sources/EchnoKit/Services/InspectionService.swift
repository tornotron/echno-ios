import Foundation
import OpenAPIRuntime
import EchnoAPI

/// Inspections: the list, one inspection, recording its check points and
/// photos, submitting it, and creating one.
///
/// Follows ``ProjectService``: an actor over a narrow endpoint, domain types
/// out, every failure through ``ResponseFailure``. Scoped to the selected
/// organization by `X-Organization-Id`, which the client adds.
///
/// Recording is one check point at a time (`PATCH .../check-items/{itemId}`),
/// so an inspector on site saves each answer as it is given and two people
/// on one checklist do not erase each other's. Submitting is the one full
/// save, and it carries the version the screen last read, so a copy someone
/// else changed in between is refused with 409 rather than overwritten.
public actor InspectionService {

    public static let defaultPageSize = 20

    private let client: any InspectionEndpoint
    private let uploader: any PhotoUploading

    package init(client: any InspectionEndpoint, uploader: any PhotoUploading = URLSessionPhotoUploader()) {
        self.client = client
        self.uploader = uploader
    }

    // MARK: Reading

    /// One page of inspections matching `filter`, newest first.
    public func inspections(
        page: Int,
        size: Int = InspectionService.defaultPageSize,
        filter: InspectionFilter = InspectionFilter()
    ) async throws -> Page<InspectionSummary> {
        typealias Query = Operations.InspectionController_listSummaries.Input.Query
        let output: Operations.InspectionController_listSummaries.Output
        do {
            output = try await client.InspectionController_listSummaries(
                .init(
                    query: Query(
                        projectId: filter.projectID,
                        status: filter.status.flatMap { Query.statusPayload(rawValue: $0.rawValue) },
                        _type: filter.type.flatMap { Query._typePayload(rawValue: $0.rawValue) },
                        category: filter.category.flatMap { Query.categoryPayload(rawValue: $0.rawValue) },
                        result: filter.result.flatMap { Query.resultPayload(rawValue: $0.rawValue) },
                        search: filter.trimmedSearch,
                        from: filter.from?.wireValue,
                        to: filter.to?.wireValue,
                        pageable: .init(page: Int32(clamping: page), size: Int32(clamping: max(1, size)))
                    )
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.listFailure
        switch output {
        case .ok(let response):
            let dto = try await ResponseBody.decode(
                try response.body.any,
                as: Components.Schemas.PageInspectionSummaryDto.self
            )
            return try Page(dto)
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

    /// One inspection in full.
    public func inspection(_ id: String) async throws -> Inspection {
        try Inspection(try await inspectionDTO(id))
    }

    private func inspectionDTO(_ id: String) async throws -> Components.Schemas.InspectionDto {
        let output: Operations.InspectionController_get.Output
        do {
            output = try await client.InspectionController_get(.init(path: .init(id: id)))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.readFailure
        switch output {
        case .ok(let response): return try await Self.dto(try response.body.any)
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

    // MARK: Recording

    /// Records the outcome of one check point. `nil` leaves a field as stored;
    /// an empty string clears it.
    ///
    /// Sent without a version on purpose: saving one check point must not be
    /// refused because someone else saved another in the meantime.
    ///
    /// - Throws: ``APIError``; 400 when not done is chosen without a remark.
    public func record(
        inspection id: String,
        item itemID: String,
        status: CheckItemStatus?,
        remarks: String? = nil,
        measurement: String? = nil
    ) async throws -> Inspection {
        let output: Operations.InspectionController_recordCheckItem.Output
        do {
            output = try await client.InspectionController_recordCheckItem(
                .init(
                    path: .init(id: id, itemId: itemID),
                    body: .json(
                        .init(
                            measurement: measurement,
                            remarks: remarks,
                            status: status.flatMap {
                                Components.Schemas.RecordCheckItemRequest.statusPayload(rawValue: $0.rawValue)
                            }
                        ))
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.recordFailure
        switch output {
        case .ok(let response): return try Inspection(try await Self.dto(try response.body.any))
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

    // MARK: Photos

    /// Uploads `photos` and attaches them to a check point.
    ///
    /// Three steps, as the backend asks: presign one upload per photo, PUT
    /// each file to its address, then attach the keys. A failed upload stops
    /// before attaching, so nothing half-uploaded is filed against the check
    /// point.
    public func addPhotos(_ photos: [PhotoUpload], inspection id: String, item itemID: String) async throws -> Inspection {
        let keys = try await upload(photos, inspection: id)
        let output: Operations.InspectionController_addCheckItemPhotos.Output
        do {
            output = try await client.InspectionController_addCheckItemPhotos(
                .init(
                    path: .init(id: id, itemId: itemID),
                    body: .json(.init(keys: keys))
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.photoFailure
        switch output {
        case .ok(let response): return try Inspection(try await Self.dto(try response.body.any))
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

    /// Uploads `photos` and attaches them to a defect.
    public func addPhotos(_ photos: [PhotoUpload], inspection id: String, defect defectID: String) async throws -> Inspection {
        let keys = try await upload(photos, inspection: id)
        let output: Operations.InspectionController_addDefectPhotos.Output
        do {
            output = try await client.InspectionController_addDefectPhotos(
                .init(
                    path: .init(id: id, defectId: defectID),
                    body: .json(.init(keys: keys))
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.photoFailure
        switch output {
        case .ok(let response): return try Inspection(try await Self.dto(try response.body.any))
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

    /// Takes one photo off a check point.
    public func removePhoto(_ key: String, inspection id: String, item itemID: String) async throws -> Inspection {
        let output: Operations.InspectionController_removeCheckItemPhoto.Output
        do {
            output = try await client.InspectionController_removeCheckItemPhoto(
                .init(
                    path: .init(id: id, itemId: itemID),
                    query: .init(key: key)
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.photoFailure
        switch output {
        case .ok(let response): return try Inspection(try await Self.dto(try response.body.any))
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

    /// Presigns and uploads `photos`, answering the key each was stored under.
    private func upload(_ photos: [PhotoUpload], inspection id: String) async throws -> [String] {
        guard !photos.isEmpty else { throw APIError(message: "Choose a photo to add.", status: 400) }
        let output: Operations.InspectionController_presignPhotos.Output
        do {
            output = try await client.InspectionController_presignPhotos(
                .init(
                    path: .init(id: id),
                    body: .json(
                        photos.map {
                            .init(contentType: $0.contentType, fileSize: Int64($0.data.count), filename: $0.filename)
                        })
                ))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.photoFailure
        let uploads: [Components.Schemas.PresignedUpload]
        switch output {
        case .ok(let response):
            uploads = try await ResponseBody.decode(try response.body.any, as: [Components.Schemas.PresignedUpload].self)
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
        guard uploads.count == photos.count else {
            Log.network.error("photo presign answered \(uploads.count, privacy: .public) of \(photos.count, privacy: .public)")
            throw APIError.decoding()
        }
        var keys: [String] = []
        for (photo, upload) in zip(photos, uploads) {
            guard let key = upload.key, let address = upload.url.flatMap(URL.init(string:)) else {
                throw APIError.decoding()
            }
            try await uploader.upload(photo.data, to: address, contentType: upload.contentType ?? photo.contentType)
            keys.append(key)
        }
        return keys
    }

    // MARK: Records

    /// The inspection's history, newest first, one page at a time.
    public func history(inspection id: String, page: Int) async throws -> Page<InspectionEvent> {
        let output: Operations.InspectionEventController_inspectionTimeline.Output
        do {
            output = try await client.InspectionEventController_inspectionTimeline(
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

    /// The files filed against the inspection as evidence.
    public func evidence(inspection id: String) async throws -> [EvidenceFile] {
        let output: Operations.InspectionController_readEvidence.Output
        do {
            output = try await client.InspectionController_readEvidence(.init(path: .init(id: id)))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.readFailure
        switch output {
        case .ok(let response):
            let rows = try await ResponseBody.decode(try response.body.any, as: [Components.Schemas.AttachmentDto].self)
            return rows.compactMap(EvidenceFile.init)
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

    /// The inspection's PDF report, as bytes.
    public func report(inspection id: String) async throws -> Data {
        let output: Operations.InspectionController_downloadReport.Output
        do {
            output = try await client.InspectionController_downloadReport(.init(path: .init(id: id)))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.reportFailure
        switch output {
        case .ok(let response): return try await Self.document(try response.body.any)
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

    /// A PDF's bytes, up to 50 MB. A body that is not a PDF is a decoding
    /// failure: a proxy's error page must not be offered as the report.
    static func document(_ body: HTTPBody) async throws -> Data {
        let data: Data
        do {
            data = try await Data(collecting: body, upTo: 50 << 20)
        } catch {
            throw APIError.from(error)
        }
        guard data.starts(with: Data("%PDF".utf8)) else { throw APIError.decoding() }
        return data
    }

    private static let reportFailure = ResponseFailure(
        "inspection report",
        messages: [
            403: "Your account cannot download this inspection's report.",
            404: "This inspection no longer exists.",
        ])

    // MARK: Submitting

    /// Submits the inspection for its verdict: marks it completed with the
    /// result its checklist earns.
    ///
    /// The backend's update replaces the whole inspection, so this reads the
    /// stored copy and sends it back unchanged apart from the status and the
    /// result, with `version`, the one the screen last read. That way every
    /// answer and photo saved one at a time goes back as stored, and a copy
    /// someone else changed since is refused with 409.
    ///
    /// - Throws: ``SubmissionRefusal`` when the server's checklist gate
    ///   refuses (422): unanswered check points, or required photos missing.
    ///   ``APIError`` otherwise, with the server's own sentence for 400 and 409.
    public func submit(_ id: String, version: Int64?) async throws -> Inspection {
        let stored = try await inspectionDTO(id)
        let request = try Self.submission(from: stored, version: version ?? stored.version)
        let output: Operations.InspectionController_update.Output
        do {
            output = try await client.InspectionController_update(.init(path: .init(id: id), body: .json(request)))
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.submitFailure
        switch output {
        case .ok(let response): return try Inspection(try await Self.dto(try response.body.any))
        case .unprocessableContent(let response):
            let data = try? await Data(collecting: try response.body.any, upTo: 256 << 10)
            if let data, let refusal = Self.refusal(in: data) {
                _ = await failure.error(422, body: HTTPBody(data))
                throw refusal
            }
            throw await failure.error(422, body: data.map { HTTPBody($0) })
        case .badRequest(let response): throw await failure.error(400, body: try? response.body.any)
        case .forbidden(let response): throw await failure.error(403, body: try? response.body.any)
        case .notFound(let response): throw await failure.error(404, body: try? response.body.any)
        case .conflict(let response): throw await failure.error(409, body: try? response.body.any)
        case .code402(let response): throw await failure.error(402, body: try? response.body.any)
        case .internalServerError(let response): throw await failure.error(500, body: try? response.body.any)
        case .badGateway(let response): throw await failure.error(502, body: try? response.body.any)
        // A 401 lands here: the document does not declare it.
        case .undocumented(let statusCode, _): throw await failure.error(statusCode)
        }
    }

    /// The stored inspection as an update request that concludes it.
    static func submission(
        from dto: Components.Schemas.InspectionDto,
        version: Int64?
    ) throws -> Components.Schemas.UpdateInspectionRequest {
        typealias Request = Components.Schemas.UpdateInspectionRequest
        let inspection = try Inspection(dto)
        let result = inspection.suggestedResult
        return Request(
            actualEndTime: dto.actualEndTime,
            actualStartTime: dto.actualStartTime,
            areaInspected: dto.areaInspected,
            attendees: dto.attendees,
            category: dto.category.flatMap { Request.categoryPayload(rawValue: $0.rawValue) },
            checkItems: (dto.checkItems ?? []).map(Self.checkItemRequest),
            clientRepresentative: dto.clientRepresentative,
            contractorId: dto.contractorId,
            defects: (dto.defects ?? []).map(Self.defectRequest),
            drawingReference: dto.drawingReference,
            duration: dto.duration,
            // The endpoint insists on an inspector. A generated compliance
            // inspection arrives without one, stored as 0, and the same
            // placeholder goes back, as echno-web sends it.
            inspectorId: dto.inspectorId ?? 0,
            location: dto.location,
            projectId: dto.projectId,
            result: Request.resultPayload(rawValue: result.rawValue),
            // The endpoint insists on a day too; one with none is scheduled
            // for the day it is submitted.
            scheduledDate: dto.scheduledDate ?? CalendarDay(.now).wireValue,
            scheduledTime: dto.scheduledTime,
            spatialNodeId: dto.spatialNodeId,
            status: .completed,
            temperature: dto.temperature,
            title: inspection.title,
            tradeId: dto.tradeId,
            _type: try require(Request._typePayload(rawValue: inspection.type.rawValue), "type", in: "UpdateInspectionRequest"),
            version: version,
            weatherConditions: dto.weatherConditions
        )
    }

    private static func checkItemRequest(_ item: Components.Schemas.InspectionCheckItemDto) -> Components.Schemas.InspectionCheckItemRequest
    {
        typealias Request = Components.Schemas.InspectionCheckItemRequest
        return Request(
            acceptanceCriterion: item.acceptanceCriterion,
            bimElementGuid: item.bimElementGuid,
            category: item.category ?? "",
            checkPoint: item.checkPoint ?? "",
            expectedValue: item.expectedValue,
            measurement: item.measurement,
            photos: item.photos,
            photosRequired: item.photosRequired,
            priority: item.priority,
            remarks: item.remarks,
            spatialNodeId: item.spatialNodeId,
            specification: item.specification,
            status: item.status.flatMap { Request.statusPayload(rawValue: $0.rawValue) } ?? .pending,
            tolerance: item.tolerance
        )
    }

    private static func defectRequest(_ defect: Components.Schemas.InspectionDefectDto) -> Components.Schemas.InspectionDefectRequest {
        typealias Request = Components.Schemas.InspectionDefectRequest
        return Request(
            category: defect.category,
            correctiveAction: defect.correctiveAction ?? "",
            description: defect.description ?? "",
            location: defect.location,
            photos: defect.photos,
            resolvedDate: defect.resolvedDate,
            responsibleParty: defect.responsibleParty,
            severity: defect.severity.flatMap { Request.severityPayload(rawValue: $0.rawValue) },
            spatialNodeId: defect.spatialNodeId,
            status: defect.status.flatMap { Request.statusPayload(rawValue: $0.rawValue) },
            targetDate: defect.targetDate
        )
    }

    /// The checklist gate's refusal in a 422 body: its sentence and the check
    /// points it named, under `unansweredItems` or `missingPhotoItems`.
    static func refusal(in data: Data) -> SubmissionRefusal? {
        struct Named: Decodable {
            let index: Int?
            let id: String?
        }
        struct Body: Decodable {
            let detail: String?
            let message: String?
            let unansweredItems: [Named]?
            let missingPhotoItems: [Named]?
        }
        guard let body = try? JSONDecoder.echno.decode(Body.self, from: data) else { return nil }
        let sentence = (body.detail ?? body.message)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let named: [Named]
        let reason: String
        if let missing = body.missingPhotoItems, !missing.isEmpty {
            named = missing
            reason = "The server has no photo for this check point."
        } else if let unanswered = body.unansweredItems, !unanswered.isEmpty {
            named = unanswered
            reason = "The server has no outcome for this check point."
        } else {
            guard let sentence, !sentence.isEmpty else { return nil }
            return SubmissionRefusal(message: sentence, rowReason: "")
        }
        return SubmissionRefusal(
            message: (sentence?.isEmpty == false ? sentence : nil) ?? "The inspection cannot be submitted yet.",
            checkItemIDs: Set(named.compactMap(\.id)),
            checkItemIndexes: Set(named.compactMap(\.index)),
            rowReason: reason
        )
    }

    // MARK: Creating

    /// Creates an inspection from `draft`.
    ///
    /// - Throws: ``APIError``, with the server's own sentence for 400.
    public func create(_ draft: InspectionDraft) async throws -> Inspection {
        let output: Operations.InspectionController_create.Output
        do {
            output = try await client.InspectionController_create(.init(body: .json(try Self.request(from: draft))))
        } catch let error as MappingError {
            throw error
        } catch {
            throw APIError.from(error)
        }
        let failure = Self.createFailure
        switch output {
        case .created(let response): return try Inspection(try await Self.dto(try response.body.any))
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

    static func request(from draft: InspectionDraft) throws -> Components.Schemas.CreateInspectionRequest {
        typealias Request = Components.Schemas.CreateInspectionRequest
        let trim = { (text: String) -> String? in
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return Request(
            areaInspected: trim(draft.areaInspected),
            category: draft.category.flatMap { Request.categoryPayload(rawValue: $0.rawValue) },
            checkItems: draft.checkPointsToSend.map {
                .init(category: $0.category, checkPoint: $0.checkPoint, photosRequired: $0.photosRequired, status: .pending)
            },
            inspectorId: try require(draft.inspectorID, "inspectorId", in: "CreateInspectionRequest"),
            location: trim(draft.location),
            projectId: draft.projectID,
            scheduledDate: draft.scheduledDate.wireValue,
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            _type: try require(Request._typePayload(rawValue: draft.type.rawValue), "type", in: "CreateInspectionRequest")
        )
    }

    private static func dto(_ body: HTTPBody) async throws -> Components.Schemas.InspectionDto {
        try await ResponseBody.decode(body, as: Components.Schemas.InspectionDto.self)
    }

    // The messages only these operations can give.
    private static let listFailure = ResponseFailure(
        "inspections",
        messages: [
            403: "Your account does not have access to this organization's inspections."
        ])
    private static let readFailure = ResponseFailure(
        "inspection",
        messages: [
            403: "Your account does not have access to this inspection.",
            404: "This inspection no longer exists.",
        ])
    private static let recordFailure = ResponseFailure(
        "record check point",
        messages: [
            403: "Your account cannot record results on this inspection.",
            404: "This check point is no longer on the inspection. Pull down to reload it.",
        ], showsDetail: [400, 409, 422])
    private static let photoFailure = ResponseFailure(
        "inspection photos",
        messages: [
            403: "Your account cannot add photos to this inspection.",
            404: "This check point is no longer on the inspection. Pull down to reload it.",
        ], showsDetail: [400, 409, 422])
    private static let submitFailure = ResponseFailure(
        "submit inspection",
        messages: [
            403: "Your account cannot submit this inspection.",
            409: "Someone else changed this inspection. Reload it and submit again.",
        ], showsDetail: [400, 409])
    private static let createFailure = ResponseFailure(
        "create inspection",
        messages: [
            403: "Your account cannot create inspections."
        ], showsDetail: [400, 422])
}

/// Puts a photo's bytes at a presigned address. A protocol so the service's
/// tests need no network.
public protocol PhotoUploading: Sendable {
    func upload(_ data: Data, to url: URL, contentType: String) async throws
}

/// Uploads with a plain `PUT`, carrying no credentials: the address itself is
/// the permission, and expires in minutes.
public struct URLSessionPhotoUploader: PhotoUploading {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func upload(_ data: Data, to url: URL, contentType: String) async throws {
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        let response: URLResponse
        do {
            (_, response) = try await session.upload(for: request, from: data)
        } catch {
            throw APIError.from(error)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            Log.network.error("photo upload failed: \(status, privacy: .public)")
            throw APIError(message: "The photo could not be uploaded. Try again.", status: status)
        }
    }
}
