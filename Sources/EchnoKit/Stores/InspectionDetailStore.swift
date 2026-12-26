import Foundation
import Observation

/// One inspection on screen: loading it, recording its check points, its
/// photos, and submitting it.
///
/// Owned by the screen, not the session: it lives as long as the inspection
/// is open. Every write answers the whole inspection, which replaces the copy
/// shown, so the screen always shows what the server holds. A failed write
/// leaves the copy as it was and says why in ``notice``.
@Observable
@MainActor
public final class InspectionDetailStore {
    public let id: String
    public private(set) var inspection: Inspection?
    public private(set) var isLoading = false
    /// Why the inspection could not be loaded, when it could not.
    public private(set) var loadError: (any Error)?
    /// The check points and defects with a write in flight, by id.
    public private(set) var busy: Set<String> = []
    public private(set) var isSubmitting = false
    /// The last failed write, worded for the person, until dismissed.
    public var notice: String?
    /// The server's refusal of the last submission, naming check points.
    public private(set) var refusal: SubmissionRefusal?
    /// Called with every inspection the server answers, so the list can show
    /// the change.
    public var onChange: ((Inspection) -> Void)?

    private let work: any InspectionWorking
    private var generation = 0

    public init(id: String, work: any InspectionWorking, inspection: Inspection? = nil) {
        self.id = id
        self.work = work
        self.inspection = inspection
    }

    public func load() async {
        guard inspection == nil, !isLoading else { return }
        await reload()
    }

    public func reload() async {
        generation &+= 1
        let generation = self.generation
        isLoading = true
        loadError = nil
        do {
            let inspection = try await work.inspection(id)
            guard generation == self.generation else { return }
            apply(inspection)
            refusal = nil
        } catch {
            guard generation == self.generation else { return }
            if !ProjectStore.isCancellation(error) { loadError = error }
        }
        isLoading = false
    }

    /// Records `status` at a check point, with a remark and a measurement
    /// when given. `nil` keeps what is stored.
    public func record(_ item: Inspection.CheckItem, status: CheckItemStatus?, remarks: String? = nil, measurement: String? = nil) async {
        await write(item.id) {
            try await $0.record(inspection: $1, item: item.id, status: status, remarks: remarks, measurement: measurement)
        }
    }

    public func addPhotos(_ photos: [PhotoUpload], to item: Inspection.CheckItem) async {
        guard !photos.isEmpty else { return }
        await write(item.id) { try await $0.addPhotos(photos, inspection: $1, item: item.id) }
    }

    public func addPhotos(_ photos: [PhotoUpload], to defect: Inspection.Defect) async {
        guard !photos.isEmpty else { return }
        await write(defect.id) { try await $0.addPhotos(photos, inspection: $1, defect: defect.id) }
    }

    public func removePhoto(_ photo: Inspection.Photo, from item: Inspection.CheckItem) async {
        await write(item.id) { try await $0.removePhoto(photo.key, inspection: $1, item: item.id) }
    }

    /// The reason a check point is highlighted: the server's, from a refused
    /// submission, or `nil`.
    public func refusalReason(for item: Inspection.CheckItem) -> String? {
        guard let refusal, let index = inspection?.checkItems.firstIndex(where: { $0.id == item.id }),
            refusal.names(item, at: index)
        else { return nil }
        return refusal.rowReason.isEmpty ? nil : refusal.rowReason
    }

    /// Submits the inspection for its verdict. Answers whether it went
    /// through. Refused locally, without a request, while a check point still
    /// needs something; the screen shows each one.
    @discardableResult
    public func submit() async -> Bool {
        guard let inspection, !isSubmitting else { return false }
        let problems = inspection.problems
        if !problems.isEmpty {
            let photoOnly = problems.allSatisfy { $0.reason == Inspection.CheckItem.missingPhotoReason }
            if photoOnly, let message = inspection.missingPhotoMessage {
                // The server's own refusal, word for word, before it is asked.
                notice = message
            } else if problems.count == 1, let first = problems.first {
                notice = first.reason
            } else {
                notice = "\(problems.count) check points still need attention before the inspection can be submitted."
            }
            return false
        }
        isSubmitting = true
        notice = nil
        refusal = nil
        defer { isSubmitting = false }
        do {
            apply(try await work.submit(id, version: inspection.version))
            return true
        } catch let refused as SubmissionRefusal {
            refusal = refused
            notice = refused.message
        } catch {
            if !ProjectStore.isCancellation(error) { notice = Self.message(for: error) }
        }
        return false
    }

    private func write(_ target: String, _ call: @Sendable (any InspectionWorking, String) async throws -> Inspection) async {
        guard !busy.contains(target) else { return }
        busy.insert(target)
        notice = nil
        defer { busy.remove(target) }
        do {
            apply(try await call(work, id))
        } catch {
            if !ProjectStore.isCancellation(error) { notice = Self.message(for: error) }
        }
    }

    private func apply(_ inspection: Inspection) {
        self.inspection = inspection
        onChange?(inspection)
    }

    static func message(for error: any Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? "Echno could not be reached. Check your connection and try again."
    }
}

/// One NCR on screen: loading it and taking it through its lifecycle.
@Observable
@MainActor
public final class NcrDetailStore {
    public let id: String
    public private(set) var ncr: Ncr?
    public private(set) var isLoading = false
    public private(set) var loadError: (any Error)?
    public private(set) var isWorking = false
    public var notice: String?
    public var onChange: ((Ncr) -> Void)?

    private let work: any NcrWorking
    private var generation = 0

    public init(id: String, work: any NcrWorking, ncr: Ncr? = nil) {
        self.id = id
        self.work = work
        self.ncr = ncr
    }

    public func load() async {
        guard ncr == nil, !isLoading else { return }
        await reload()
    }

    public func reload() async {
        generation &+= 1
        let generation = self.generation
        isLoading = true
        loadError = nil
        do {
            let ncr = try await work.ncr(id)
            guard generation == self.generation else { return }
            apply(ncr)
        } catch {
            guard generation == self.generation else { return }
            if !ProjectStore.isCancellation(error) { loadError = error }
        }
        isLoading = false
    }

    /// A step the NCR can take, as the screen offers it.
    public enum Step: Hashable, Sendable, Identifiable {
        case assign(siteEngineerID: Int64, targetDate: CalendarDay?)
        case completeCorrectiveAction(remarks: String)
        case verify(remarks: String)
        case reject(remarks: String)
        case reopen(remarks: String)
        case close

        public var id: String {
            switch self {
            case .assign: "assign"
            case .completeCorrectiveAction: "complete"
            case .verify: "verify"
            case .reject: "reject"
            case .reopen: "reopen"
            case .close: "close"
            }
        }
    }

    /// Takes `step`. Answers whether it went through.
    @discardableResult
    public func take(_ step: Step) async -> Bool {
        guard !isWorking else { return false }
        isWorking = true
        notice = nil
        defer { isWorking = false }
        do {
            let id = id
            let updated: Ncr =
                switch step {
                case .assign(let engineer, let date): try await work.assign(id, to: engineer, targetDate: date)
                case .completeCorrectiveAction(let remarks): try await work.completeCorrectiveAction(id, remarks: remarks)
                case .verify(let remarks): try await work.verify(id, remarks: remarks)
                case .reject(let remarks): try await work.reject(id, remarks: remarks)
                case .reopen(let remarks): try await work.reopen(id, remarks: remarks)
                case .close: try await work.close(id)
                }
            apply(updated)
            return true
        } catch {
            if !ProjectStore.isCancellation(error) { notice = InspectionDetailStore.message(for: error) }
            return false
        }
    }

    private func apply(_ ncr: Ncr) {
        self.ncr = ncr
        onChange?(ncr)
    }
}

/// Which NCR steps to offer, from its status and what the user may do.
public enum NcrSteps {
    /// The kinds of step to offer on `ncr`.
    public enum Kind: CaseIterable, Sendable, Hashable, Identifiable {
        case assign, completeCorrectiveAction, verify, reject, reopen, close

        public var id: Self { self }
    }

    /// The steps the lifecycle allows from the NCR's status that `can` says
    /// the user holds. Assigning needs `ncrs:edit`; reporting the work done,
    /// `ncrs:report-corrective-action`; the sign-offs, quality or safety sign-off
    /// by the NCR's type.
    public static func offered(for ncr: Ncr, can: (String, String) -> Bool) -> [Kind] {
        let next = ncr.status.next
        let signOff = can("ncrs", ncr.type == .safety ? "sign-off-safety" : "sign-off-quality")
        var steps: [Kind] = []
        if next.contains(.assigned), can("ncrs", "edit") { steps.append(.assign) }
        if next.contains(.correctiveActionComplete), can("ncrs", "report-corrective-action") {
            steps.append(.completeCorrectiveAction)
        }
        if signOff {
            if next.contains(.verified) { steps.append(.verify) }
            if next.contains(.rejected) { steps.append(.reject) }
            if next.contains(.closed) { steps.append(.close) }
            if next.contains(.reopened) { steps.append(.reopen) }
        }
        return steps
    }
}
