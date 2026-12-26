import Foundation
import EchnoAPI

/// One entry in the history of an inspection or an NCR: what happened, when,
/// and by what kind of actor.
///
/// Read from the event log (`GET /inspections/{id}/events`,
/// `/ncrs/{id}/events`). The log names the actor by id only, so the entry
/// says whether a person, a device, the AI or the system acted, and no more.
public struct InspectionEvent: Sendable, Hashable, Identifiable {
    public let id: String
    /// The backend's dot-namespaced kind, such as `check_item.result.recorded`.
    public let kind: String
    public let occurredAt: Date?
    public let note: String?
    public let actor: Actor

    public enum Actor: String, Sendable, Hashable {
        case person, device, ai, system
    }

    public init(id: String, kind: String, occurredAt: Date?, note: String? = nil, actor: Actor = .person) {
        self.id = id
        self.kind = kind
        self.occurredAt = occurredAt
        self.note = note
        self.actor = actor
    }

    /// The event in words. A kind the app does not know yet is shown from its
    /// own name, so a new kind of event still reads.
    public var summary: String {
        switch kind {
        case "inspection.created": "Inspection created"
        case "inspection.updated": "Inspection updated"
        case "inspection.status.changed": "Status changed"
        case "inspection.result.recorded": "Result recorded"
        case "inspection.cancelled": "Inspection cancelled"
        case "inspection.generated": "Inspection generated"
        case "check_item.result.recorded": "Check point recorded"
        case "check_item.remarks.recorded": "Check point remark added"
        case "check_item.photos.changed": "Check point photos changed"
        case "defect.created": "Defect raised"
        case "defect.updated": "Defect updated"
        case "defect.status.changed": "Defect status changed"
        case "defect.photos.changed": "Defect photos changed"
        case "ncr.created": "NCR raised"
        case "ncr.assigned": "NCR assigned"
        case "ncr.corrective_action.complete": "Corrective action reported"
        case "ncr.verified", "ncr.verified.without_reinspection": "NCR verified"
        case "ncr.rejected": "Corrective action rejected"
        case "ncr.closed": "NCR closed"
        case "ncr.reopened": "NCR reopened"
        case "observation.created": "Observation recorded"
        case "observation.reviewed": "Observation reviewed"
        case "reinspection.scheduled": "Reinspection scheduled"
        case "reinspection.outcome.recorded": "Reinspection outcome recorded"
        case "evidence.attached": "File attached"
        case "evidence.removed": "File removed"
        default:
            kind.replacingOccurrences(of: "_", with: " ")
                .split(separator: ".")
                .joined(separator: " ")
                .capitalizedFirst
        }
    }

    /// Who acted, in words, when it was not a person.
    public var actorLabel: String? {
        switch actor {
        case .person: nil
        case .device: "From a device"
        case .ai: "By Echno AI"
        case .system: "By Echno"
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension InspectionEvent {
    init?(_ dto: Components.Schemas.InspectionEventDto) {
        guard let id = dto.id, let kind = dto.eventType else { return nil }
        let actor: Actor =
            switch dto.actorType {
            case .DEVICE: .device
            case .AI: .ai
            case .SYSTEM: .system
            case .USER, nil: .person
            }
        let note = dto.note?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(id: id, kind: kind, occurredAt: dto.occurredAt, note: note?.isEmpty == false ? note : nil, actor: actor)
    }
}

extension Page where Item == InspectionEvent {
    init(_ dto: Components.Schemas.PageInspectionEventDto) {
        self.init(
            items: (dto.content ?? []).compactMap(InspectionEvent.init),
            number: Int(dto.number ?? 0),
            hasMore: dto.last == false,
            totalCount: dto.totalElements.map(Int.init)
        )
    }
}

/// A file filed against an inspection as evidence: a drawing, a test
/// certificate, a report.
public struct EvidenceFile: Sendable, Hashable, Identifiable {
    public let id: Int64
    public let name: String
    public let contentType: String?
    public let size: Int64?
    /// Where to open it. Short-lived, so read it again rather than keep it.
    public let url: URL?

    public init(id: Int64, name: String, contentType: String? = nil, size: Int64? = nil, url: URL? = nil) {
        self.id = id
        self.name = name
        self.contentType = contentType
        self.size = size
        self.url = url
    }
}

extension EvidenceFile {
    init?(_ dto: Components.Schemas.AttachmentDto) {
        guard let id = dto.id else { return nil }
        let name = dto.fileName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(
            id: id,
            name: name?.isEmpty == false ? name! : "File \(id)",
            contentType: dto.contentType,
            size: dto.fileSize,
            url: dto.url.flatMap(URL.init(string:))
        )
    }
}
