import SwiftUI
import EchnoKit

/// One inspection: what it is, its figures, the checklist to record, its
/// defects, files, history and NCRs, the PDF report, and Submit.
///
/// Recording saves each check point as it is answered, so nothing is lost if
/// the inspector stops halfway. Submit concludes the inspection with the
/// result its checklist earns; the server checks the checklist again and
/// says which check points stop it, and those are highlighted.
struct InspectionDetailView: View {
    let module: InspectionModule
    @State private var store: InspectionDetailStore
    @State private var confirmsSubmit = false
    @State private var remarkTarget: RemarkTarget?
    @State private var ncrDraft: NcrDraft?

    init(module: InspectionModule, id: String, title: String) {
        self.module = module
        self.title = title
        _store = State(initialValue: InspectionDetailStore(id: id, work: module.work))
    }

    private let title: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Echno.Space.lg) {
                if let inspection = store.inspection {
                    content(inspection)
                } else if let error = store.loadError {
                    ErrorState(title: "Couldn't Load the Inspection", message: inspectionMessage(error)) {
                        Task { await store.reload() }
                    }
                } else {
                    LoadingState().frame(minHeight: 240)
                }
            }
            .padding(.horizontal, Echno.Space.xl)
            .padding(.vertical, Echno.Space.lg)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(Echno.background)
        .navigationTitle(store.inspection?.number ?? title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await Task { await store.reload() }.value }
        .task {
            store.onChange = { [module] inspection in
                module.inspections.replace(InspectionSummary(inspection))
            }
            await store.load()
        }
        .sheet(item: $remarkTarget) { target in
            NavigationStack {
                RemarkSheet(target: target) { status, remarks, measurement in
                    remarkTarget = nil
                    Task { await store.record(target.item, status: status, remarks: remarks, measurement: measurement) }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $ncrDraft) { draft in
            NavigationStack {
                RaiseNcrView(module: module, draft: draft) { _ in
                    ncrDraft = nil
                    Task { await module.ncrs.reload() }
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ inspection: Inspection) -> some View {
        let canEdit = inspection.isEditable && module.access.can("inspections", "edit", projectID: inspection.projectID)

        header(inspection)
        figures(inspection)

        if let notice = store.notice {
            NoticeCard(message: notice) { store.notice = nil }
        }

        if inspection.checkItems.isEmpty {
            EmptyState(title: "No Check Points", message: "This inspection has no checklist yet. Check points are added on the web.")
        }
        ForEach(inspection.sections, id: \.name) { section in
            SectionHeader(title: section.name)
            VStack(spacing: Echno.Space.md) {
                ForEach(section.items) { item in
                    CheckItemRow(
                        item: item,
                        canEdit: canEdit,
                        isBusy: store.busy.contains(item.id),
                        flag: store.refusalReason(for: item),
                        record: { status in answer(item, status) },
                        editRemark: { remarkTarget = RemarkTarget(item: item, status: item.status == .pending ? nil : item.status) },
                        addPhotos: { photos in Task { await store.addPhotos(photos, to: item) } },
                        removePhoto: { photo in Task { await store.removePhoto(photo, from: item) } }
                    )
                }
            }
        }

        defects(inspection, canEdit: canEdit)
        records(inspection)

        if canEdit, !inspection.checkItems.isEmpty {
            EchnoPrimaryButton(title: "Submit Inspection", isLoading: store.isSubmitting, isEnabled: store.busy.isEmpty) {
                confirmsSubmit = true
            }
            .padding(.top, Echno.Space.md)
            .confirmationDialog(
                "Submit this inspection?",
                isPresented: $confirmsSubmit,
                titleVisibility: .visible
            ) {
                Button("Submit as \(inspection.suggestedResult.label)") {
                    Task { await store.submit() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Compliance is \(inspection.compliance)%. Once submitted, the checklist can no longer be changed here.")
            }
        }
    }

    /// Records `status`, asking first for the remark the backend needs when
    /// a check point fails or is not done.
    private func answer(_ item: Inspection.CheckItem, _ status: CheckItemStatus) {
        let hasRemark = item.remarks?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        if (status == .failed || status == .notDone) && !hasRemark {
            remarkTarget = RemarkTarget(item: item, status: status)
        } else {
            Task { await store.record(item, status: status) }
        }
    }

    private func header(_ inspection: Inspection) -> some View {
        VStack(alignment: .leading, spacing: Echno.Space.md) {
            HStack(spacing: Echno.Space.sm) {
                Tag(text: inspection.status.label, tone: inspection.status.tone)
                if let result = inspection.result, result != .pending {
                    Tag(text: result.label, tone: result.tone)
                }
                if let risk = inspection.riskLevel {
                    Tag(text: risk.label, tone: risk == .high || risk == .critical ? .danger : .neutral)
                }
            }
            Text(inspection.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Echno.foreground)
            VStack(alignment: .leading, spacing: Echno.Space.xs) {
                ForEach(details(inspection), id: \.0) { row in
                    HStack(alignment: .firstTextBaseline) {
                        Text(row.0).foregroundStyle(Echno.mutedForeground).frame(width: 96, alignment: .leading)
                        Text(row.1).foregroundStyle(Echno.foreground)
                    }
                    .font(.subheadline)
                }
            }
        }
        .padding(Echno.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .echnoCard()
    }

    private func details(_ inspection: Inspection) -> [(String, String)] {
        var rows: [(String, String)] = [("Type", inspection.type.label)]
        if let category = inspection.category { rows.append(("Category", category.label)) }
        if let project = inspection.projectName, !project.isEmpty { rows.append(("Project", project)) }
        if let location = inspection.location, !location.isEmpty { rows.append(("Location", location)) }
        if let area = inspection.areaInspected, !area.isEmpty { rows.append(("Area", area)) }
        if let trade = inspection.tradeName, !trade.isEmpty { rows.append(("Trade", trade)) }
        if let day = inspection.scheduledDate {
            rows.append(("Scheduled", [day.display, inspection.scheduledTime].compactMap(\.self).joined(separator: " ")))
        }
        if let inspector = inspection.inspectorName, !inspector.isEmpty { rows.append(("Inspector", inspector)) }
        return rows
    }

    private func figures(_ inspection: Inspection) -> some View {
        HStack {
            InspectionFigure(value: "\(inspection.answeredCount)/\(inspection.checkItems.count)", caption: "Recorded")
            InspectionFigure(value: "\(inspection.compliance)%", caption: "Compliance")
            InspectionFigure(
                value: "\(inspection.defects.count)",
                caption: "Defects",
                tone: inspection.criticalDefects > 0 ? Echno.destructive : Echno.foreground
            )
            if inspection.isEditable {
                InspectionFigure(value: inspection.suggestedResult.label, caption: "On track for")
            }
        }
        .padding(Echno.Space.lg)
        .echnoCard()
    }

    @ViewBuilder
    private func defects(_ inspection: Inspection, canEdit: Bool) -> some View {
        if !inspection.defects.isEmpty {
            SectionHeader(title: "Defects")
            VStack(spacing: Echno.Space.md) {
                ForEach(inspection.defects) { defect in
                    DefectCard(
                        defect: defect,
                        canAddPhotos: canEdit,
                        canRaiseNcr: module.access.can("ncrs", "create", projectID: inspection.projectID),
                        isBusy: store.busy.contains(defect.id),
                        addPhotos: { photos in Task { await store.addPhotos(photos, to: defect) } },
                        raiseNcr: {
                            ncrDraft = NcrDraft(
                                inspectionID: inspection.id,
                                defectID: defect.id,
                                title: String(defect.description.prefix(120)),
                                description: defect.description,
                                severity: defect.severity
                            )
                        }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func records(_ inspection: Inspection) -> some View {
        SectionHeader(title: "Records")
        VStack(spacing: 0) {
            NavigationLink {
                NcrListForInspection(module: module, inspection: inspection)
            } label: {
                RecordRow(symbol: "exclamationmark.bubble", title: "NCRs")
            }
            Divider()
            NavigationLink {
                EvidenceListView(module: module, inspectionID: inspection.id)
            } label: {
                RecordRow(symbol: "paperclip", title: "Files")
            }
            Divider()
            NavigationLink {
                HistoryView(title: "History") { page in try await module.work.history(inspection: inspection.id, page: page) }
            } label: {
                RecordRow(symbol: "clock.arrow.circlepath", title: "History")
            }
            Divider()
            HStack {
                PDFButton(title: "Inspection Report (PDF)", filename: inspection.number.isEmpty ? "Inspection" : inspection.number) {
                    try await module.work.report(inspection: inspection.id)
                }
                Spacer()
            }
            .frame(minHeight: 48)
            if module.access.can("ncrs", "create", projectID: inspection.projectID) {
                Divider()
                Button {
                    ncrDraft = NcrDraft(inspectionID: inspection.id)
                } label: {
                    RecordRow(symbol: "plus.circle", title: "Raise an NCR", showsChevron: false)
                }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Echno.Space.lg)
        .echnoCard()
    }
}

/// A row in the Records card.
private struct RecordRow: View {
    let symbol: String
    let title: String
    var showsChevron = true

    var body: some View {
        HStack(spacing: Echno.Space.md) {
            Image(systemName: symbol).foregroundStyle(Echno.primary).frame(width: 24)
            Text(title).foregroundStyle(Echno.foreground)
            Spacer()
            if showsChevron { Chevron() }
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

/// What the remark sheet is for: a check point, and the outcome being
/// recorded with it, if any.
struct RemarkTarget: Identifiable {
    let item: Inspection.CheckItem
    let status: CheckItemStatus?
    var id: String { item.id }
}

// MARK: - Check point

/// One check point: what to check, its outcome buttons, its remark and
/// measurement, and its photos.
private struct CheckItemRow: View {
    let item: Inspection.CheckItem
    let canEdit: Bool
    let isBusy: Bool
    /// The server's reason this row stopped a submission.
    let flag: String?
    let record: (CheckItemStatus) -> Void
    let editRemark: () -> Void
    let addPhotos: ([PhotoUpload]) -> Void
    let removePhoto: (Inspection.Photo) -> Void

    private var warning: String? {
        flag ?? (item.isMissingRequiredPhoto ? "A photo is required for this check point." : nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.sm) {
            HStack(alignment: .top) {
                Text(item.checkPoint)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Echno.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isBusy {
                    ProgressView().controlSize(.small)
                } else if !canEdit || item.status != .pending {
                    Tag(text: item.status.label, tone: item.status.tone)
                }
            }
            if item.photosRequired {
                Label(
                    item.photos.isEmpty ? "Photo required" : "Photo required, added",
                    systemImage: item.photos.isEmpty ? "camera.badge.ellipsis" : "checkmark.circle"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(item.photos.isEmpty ? Echno.warning : Echno.success)
            }
            if let spec = specification {
                Text(spec).font(.caption).foregroundStyle(Echno.mutedForeground)
            }
            if canEdit {
                HStack(spacing: Echno.Space.xs) {
                    ForEach(CheckItemStatus.answers) { status in
                        OutcomeButton(status: status, isSelected: item.status == status, isEnabled: !isBusy) {
                            record(status)
                        }
                    }
                }
            }
            if let remarks = item.remarks, !remarks.isEmpty {
                Text(remarks).font(.footnote).foregroundStyle(Echno.foreground)
            }
            if let measurement = item.measurement, !measurement.isEmpty {
                Text("Measured: \(measurement)").font(.footnote).foregroundStyle(Echno.mutedForeground)
            }
            if !item.photos.isEmpty {
                PhotoStrip(photos: item.photos, remove: canEdit ? removePhoto : nil)
            }
            if canEdit {
                HStack(spacing: Echno.Space.lg) {
                    AddPhotoMenu(title: item.photosRequired ? "Add Photo (Required)" : "Add Photo", isBusy: isBusy, add: addPhotos)
                    Button(item.remarks?.isEmpty == false ? "Edit Remark" : "Add Remark", systemImage: "text.bubble", action: editRemark)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Echno.primary)
                        .disabled(isBusy)
                }
            }
            if let warning {
                Label(warning, systemImage: "exclamationmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(Echno.destructive)
            }
        }
        .padding(Echno.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .echnoCard()
        .overlay(
            RoundedRectangle(cornerRadius: Echno.Radius.card)
                .stroke(flag == nil ? .clear : Echno.destructive, lineWidth: 2)
        )
    }

    private var specification: String? {
        var parts: [String] = []
        if let expected = item.expectedValue, !expected.isEmpty { parts.append("Expected \(expected)") }
        if let tolerance = item.tolerance, !tolerance.isEmpty { parts.append("Tolerance \(tolerance)") }
        if let spec = item.specification, !spec.isEmpty { parts.append(spec) }
        if let criterion = item.acceptanceCriterion, !criterion.isEmpty { parts.append(criterion) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Pass, Fail, N/A or Not Done: filled in its tone when chosen.
private struct OutcomeButton: View {
    let status: CheckItemStatus
    let isSelected: Bool
    let isEnabled: Bool
    let action: () -> Void

    private var color: Color {
        switch status.tone {
        case .success: Echno.success
        case .danger: Echno.destructive
        case .warning: Echno.warning
        default: Echno.mutedForeground
        }
    }

    var body: some View {
        Button(action: action) {
            Text(status.label)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 36)
                .foregroundStyle(isSelected ? Color.white : color)
                .background(isSelected ? color : Echno.card, in: RoundedRectangle(cornerRadius: Echno.Radius.tile))
                .overlay(RoundedRectangle(cornerRadius: Echno.Radius.tile).stroke(color.opacity(0.6), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .pointerHighlight(.rect(cornerRadius: Echno.Radius.tile))
        .disabled(!isEnabled)
        .accessibilityLabel(status.label)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// The remark, and a measurement, for a check point; with the outcome being
/// recorded, when the remark is what that outcome needs.
private struct RemarkSheet: View {
    let target: RemarkTarget
    let save: (CheckItemStatus?, String?, String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var remarks: String
    @State private var measurement: String

    init(target: RemarkTarget, save: @escaping (CheckItemStatus?, String?, String?) -> Void) {
        self.target = target
        self.save = save
        _remarks = State(initialValue: target.item.remarks ?? "")
        _measurement = State(initialValue: target.item.measurement ?? "")
    }

    private var needsRemark: Bool { target.status == .failed || target.status == .notDone }
    private var trimmed: String { remarks.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            SwiftUI.Section {
                Text(target.item.checkPoint).font(.subheadline.weight(.semibold))
                if let status = target.status {
                    LabeledContent("Outcome", value: status.label)
                }
            }
            SwiftUI.Section {
                TextField(needsRemark ? "What was found (required)" : "Remark", text: $remarks, axis: .vertical)
                    .lineLimit(3...8)
            } header: {
                Text("Remark")
            } footer: {
                if target.status == .failed { Text("Say what was wrong, so it can be put right.") }
                if target.status == .notDone { Text("Say why this check point was not carried out.") }
            }
            SwiftUI.Section("Measurement") {
                TextField("Measured value", text: $measurement)
            }
        }
        .navigationTitle("Check Point")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    let measured = measurement.trimmingCharacters(in: .whitespacesAndNewlines)
                    save(
                        target.status,
                        trimmed == (target.item.remarks ?? "") ? nil : trimmed,
                        measured == (target.item.measurement ?? "") ? nil : measured
                    )
                }
                .disabled(needsRemark && trimmed.isEmpty)
            }
        }
    }
}

// MARK: - Defect

private struct DefectCard: View {
    let defect: Inspection.Defect
    let canAddPhotos: Bool
    let canRaiseNcr: Bool
    let isBusy: Bool
    let addPhotos: ([PhotoUpload]) -> Void
    let raiseNcr: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.sm) {
            HStack(spacing: Echno.Space.sm) {
                if let severity = defect.severity { Tag(text: severity.label, tone: severity.tone) }
                if let status = defect.status { Tag(text: status.label, tone: status.tone) }
                Spacer()
                if isBusy { ProgressView().controlSize(.small) }
            }
            Text(defect.description).font(.subheadline.weight(.semibold)).foregroundStyle(Echno.foreground)
            if !defect.correctiveAction.isEmpty {
                Text("Corrective action: \(defect.correctiveAction)").font(.footnote).foregroundStyle(Echno.foreground)
            }
            let meta = [defect.location, defect.responsibleParty, defect.targetDate.map { "Due \($0.display)" }]
                .compactMap { $0?.isEmpty == false ? $0 : nil }
            if !meta.isEmpty {
                Text(meta.joined(separator: " · ")).font(.caption).foregroundStyle(Echno.mutedForeground)
            }
            if !defect.photos.isEmpty { PhotoStrip(photos: defect.photos) }
            HStack(spacing: Echno.Space.lg) {
                if canAddPhotos { AddPhotoMenu(isBusy: isBusy, add: addPhotos) }
                if canRaiseNcr {
                    Button("Raise NCR", systemImage: "exclamationmark.bubble", action: raiseNcr)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Echno.primary)
                }
            }
        }
        .padding(Echno.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .echnoCard()
    }
}

// MARK: - Files and history

/// The files filed against an inspection, each opening in the browser.
struct EvidenceListView: View {
    let module: InspectionModule
    let inspectionID: String
    @State private var files: [EvidenceFile]?
    @State private var failure: String?
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            if let failure {
                Text(failure).foregroundStyle(Echno.destructive)
            } else if let files, files.isEmpty {
                Text("No files are attached to this inspection.").foregroundStyle(Echno.mutedForeground)
            }
            ForEach(files ?? []) { file in
                Button {
                    if let url = file.url { openURL(url) }
                } label: {
                    HStack {
                        Image(systemName: "doc").foregroundStyle(Echno.primary)
                        VStack(alignment: .leading) {
                            Text(file.name).foregroundStyle(Echno.foreground)
                            if let size = file.size {
                                Text(size.formatted(.byteCount(style: .file))).font(.caption).foregroundStyle(Echno.mutedForeground)
                            }
                        }
                    }
                }
                .disabled(file.url == nil)
            }
        }
        .overlay { if files == nil && failure == nil { ProgressView() } }
        .navigationTitle("Files")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        do {
            files = try await module.work.evidence(inspection: inspectionID)
            failure = nil
        } catch {
            if !Task.isCancelled { failure = inspectionMessage(error) }
        }
    }
}

/// A history, newest first, page by page.
struct HistoryView: View {
    let title: String
    let fetch: (Int) async throws -> Page<InspectionEvent>
    @State private var events: [InspectionEvent] = []
    @State private var nextPage: Int? = 0
    @State private var failure: String?
    @State private var isLoading = false

    var body: some View {
        List {
            if let failure {
                Text(failure).foregroundStyle(Echno.destructive)
            }
            if events.isEmpty, nextPage == nil, failure == nil {
                Text("Nothing has been recorded yet.").foregroundStyle(Echno.mutedForeground)
            }
            ForEach(events) { event in
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.summary).foregroundStyle(Echno.foreground)
                    if let note = event.note {
                        Text(note).font(.footnote).foregroundStyle(Echno.foreground)
                    }
                    let meta = [event.occurredAt?.formatted(date: .abbreviated, time: .shortened), event.actorLabel].compactMap(\.self)
                    if !meta.isEmpty {
                        Text(meta.joined(separator: " · ")).font(.caption).foregroundStyle(Echno.mutedForeground)
                    }
                }
                .onAppear {
                    if event.id == events.last?.id { Task { await loadMore() } }
                }
            }
        }
        .overlay { if isLoading && events.isEmpty { ProgressView() } }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if events.isEmpty { await loadMore() } }
    }

    private func loadMore() async {
        guard let page = nextPage, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await fetch(page)
            let known = Set(events.map(\.id))
            events += result.items.filter { !known.contains($0.id) }
            nextPage = result.hasMore ? result.number + 1 : nil
            failure = nil
        } catch {
            if !Task.isCancelled { failure = inspectionMessage(error) }
        }
    }
}
