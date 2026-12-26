import SwiftUI
import EchnoKit

// MARK: - List

/// The NCR list: search, status chips, open only, and the cards.
struct NcrListContent: View {
    @Environment(InspectionModule.self) private var module
    @State private var searchText = ""

    private var store: NcrListStore { module.ncrs }

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.md) {
            InspectionSearchField(text: $searchText, prompt: "Search title or number")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Echno.Space.sm) {
                    InspectionChip(title: "Open", isSelected: store.filter.openOnly) {
                        var filter = store.filter
                        filter.openOnly.toggle()
                        filter.status = nil
                        Task { await store.apply(filter) }
                    }
                    ForEach(NcrStatus.allCases) { status in
                        InspectionChip(title: status.label, tone: status.tone, isSelected: store.filter.status == status) {
                            var filter = store.filter
                            filter.status = filter.status == status ? nil : status
                            filter.openOnly = false
                            Task { await store.apply(filter) }
                        }
                    }
                }
                .padding(.horizontal, Echno.Space.xl)
            }
            .padding(.horizontal, -Echno.Space.xl)
            if let total = store.totalCount, store.hasLoaded {
                Text(total == 1 ? "1 NCR" : "\(total) NCRs").font(.footnote).foregroundStyle(Echno.mutedForeground)
            }
            if store.isLoading, store.hasLoaded { UpdatingIndicator() }
            NcrCards(module: module, store: store)
        }
        .onAppear { searchText = store.filter.search }
        .task(id: searchText) {
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed != (store.filter.trimmedSearch ?? "") else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            var filter = store.filter
            filter.search = searchText
            await store.apply(filter)
        }
    }
}

/// The NCRs raised from one inspection, with its punch list.
struct NcrListForInspection: View {
    let module: InspectionModule
    let inspection: Inspection
    @State private var store: NcrListStore

    init(module: InspectionModule, inspection: Inspection) {
        self.module = module
        self.inspection = inspection
        let work = module.ncrWork
        _store = State(
            initialValue: NcrListStore(filter: NcrFilter(inspectionID: inspection.id)) {
                try await work.ncrs(page: $0, size: $1, filter: $2)
            })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Echno.Space.md) {
                NcrCards(module: module, store: store)
            }
            .padding(.horizontal, Echno.Space.xl)
            .padding(.vertical, Echno.Space.lg)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(Echno.background)
        .navigationTitle("NCRs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                PDFButton(title: "Punch List", filename: "Punch list \(inspection.number)") {
                    try await module.ncrWork.punchList(inspection: inspection.id)
                }
            }
        }
        .refreshable { await Task { await store.reload() }.value }
        .task { await store.load() }
    }
}

/// The cards of an NCR list, with its loading, empty and failed states.
private struct NcrCards: View {
    let module: InspectionModule
    let store: NcrListStore

    var body: some View {
        if store.items.isEmpty {
            if store.isLoading || (!store.hasLoaded && store.error == nil) {
                LoadingState().frame(minHeight: 240)
            } else if let error = store.error {
                ErrorState(title: "Couldn't Load the NCRs", message: inspectionMessage(error)) {
                    Task { await store.reload() }
                }
            } else {
                EmptyState(title: "No NCRs", message: "Non-conformance reports raised from inspections will appear here.")
            }
        } else {
            LazyVStack(spacing: Echno.Space.md) {
                ForEach(Array(store.items.enumerated()), id: \.element.id) { index, ncr in
                    NavigationLink {
                        NcrDetailView(module: module, ncr: ncr) { store.replace($0) }
                    } label: {
                        NcrCard(ncr: ncr)
                    }
                    .buttonStyle(.plain)
                    .pointerHighlight(.rect(cornerRadius: Echno.Radius.card))
                    .onAppear {
                        if index >= store.items.count - 5 { Task { await store.loadMore() } }
                    }
                }
                if store.isLoadingMore {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
    }
}

private struct NcrCard: View {
    let ncr: Ncr

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.sm) {
            HStack(spacing: Echno.Space.sm) {
                Tag(text: ncr.status.label, tone: ncr.status.tone)
                if let severity = ncr.severity { Tag(text: severity.label, tone: severity.tone) }
                if ncr.isOverdue() { Tag(text: "Overdue", tone: .danger) }
                Spacer()
                Text(ncr.number).font(.caption.monospaced()).foregroundStyle(Echno.mutedForeground)
            }
            Text(ncr.title).font(.headline).foregroundStyle(Echno.foreground).multilineTextAlignment(.leading)
            let meta = [
                ncr.type.label,
                ncr.projectName,
                ncr.siteEngineerName.map { "Assigned to \($0)" },
                ncr.targetDate.map { "Due \($0.display)" },
            ].compactMap { $0?.isEmpty == false ? $0 : nil }
            Text(meta.joined(separator: " · ")).font(.footnote).foregroundStyle(Echno.mutedForeground)
        }
        .padding(Echno.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .echnoCard()
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Detail

/// One NCR: what was found, who owns the fix, its remarks, and the steps the
/// user may take from where it stands.
struct NcrDetailView: View {
    let module: InspectionModule
    @State private var store: NcrDetailStore
    @State private var step: NcrSteps.Kind?
    private let changed: (Ncr) -> Void

    init(module: InspectionModule, ncr: Ncr, changed: @escaping (Ncr) -> Void = { _ in }) {
        self.module = module
        self.changed = changed
        _store = State(initialValue: NcrDetailStore(id: ncr.id, work: module.ncrWork, ncr: ncr))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Echno.Space.lg) {
                if let ncr = store.ncr {
                    content(ncr)
                } else if let error = store.loadError {
                    ErrorState(title: "Couldn't Load the NCR", message: inspectionMessage(error)) {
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
        .navigationTitle(store.ncr?.number ?? "NCR")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await Task { await store.reload() }.value }
        .task {
            store.onChange = changed
            await store.reload()
        }
        .sheet(item: $step) { kind in
            NavigationStack {
                NcrStepSheet(module: module, kind: kind, ncr: store.ncr) { step in
                    let done = await store.take(step)
                    if done { self.step = nil }
                    return done
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder
    private func content(_ ncr: Ncr) -> some View {
        VStack(alignment: .leading, spacing: Echno.Space.md) {
            HStack(spacing: Echno.Space.sm) {
                Tag(text: ncr.status.label, tone: ncr.status.tone)
                Tag(text: ncr.type.label, tone: .neutral)
                if let severity = ncr.severity { Tag(text: severity.label, tone: severity.tone) }
                if ncr.isOverdue() { Tag(text: "Overdue", tone: .danger) }
            }
            Text(ncr.title).font(.title3.weight(.semibold)).foregroundStyle(Echno.foreground)
            if !ncr.description.isEmpty {
                Text(ncr.description).font(.subheadline).foregroundStyle(Echno.foreground)
            }
        }
        .padding(Echno.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .echnoCard()

        if let notice = store.notice {
            NoticeCard(message: notice) { store.notice = nil }
        }

        DetailCard {
            let rows = details(ncr)
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                DetailRow(label: row.0, value: row.1, showsRule: index < rows.count - 1)
            }
        }

        let steps = NcrSteps.offered(for: ncr) { area, action in module.access.can(area, action) }
        if !steps.isEmpty {
            SectionHeader(title: "Next Step")
            VStack(spacing: Echno.Space.sm) {
                ForEach(steps, id: \.self) { kind in
                    if kind == steps.first {
                        EchnoPrimaryButton(title: kind.title, isLoading: store.isWorking) { step = kind }
                    } else {
                        EchnoSecondaryButton(title: kind.title, isEnabled: !store.isWorking) { step = kind }
                    }
                }
            }
        }

        SectionHeader(title: "Records")
        VStack(spacing: 0) {
            NavigationLink {
                HistoryView(title: "NCR History") { page in try await module.ncrWork.history(ncr: ncr.id, page: page) }
            } label: {
                HStack {
                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(Echno.primary).frame(width: 24)
                    Text("History").foregroundStyle(Echno.foreground)
                    Spacer()
                    Chevron()
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pointerHighlight(.rect)
        }
        .padding(.horizontal, Echno.Space.lg)
        .echnoCard()
    }

    private func details(_ ncr: Ncr) -> [(String, String)] {
        var rows: [(String, String)] = []
        let inspection = [ncr.inspectionNumber, ncr.inspectionTitle].compactMap { $0?.isEmpty == false ? $0 : nil }
        if !inspection.isEmpty { rows.append(("Inspection", inspection.joined(separator: " · "))) }
        if let project = ncr.projectName { rows.append(("Project", project)) }
        if let raisedBy = ncr.raisedByName { rows.append(("Raised by", raisedBy)) }
        rows.append(("Site engineer", ncr.siteEngineerName ?? "Not assigned"))
        if let target = ncr.targetDate { rows.append(("Target date", target.display)) }
        if let remarks = ncr.correctiveActionRemarks, !remarks.isEmpty { rows.append(("Corrective action", remarks)) }
        if let remarks = ncr.verificationRemarks, !remarks.isEmpty { rows.append(("Verification", remarks)) }
        if let verifiedBy = ncr.verifiedByName { rows.append(("Verified by", verifiedBy)) }
        if let closedBy = ncr.closedByName { rows.append(("Closed by", closedBy)) }
        return rows
    }
}

extension NcrSteps.Kind {
    var title: String {
        switch self {
        case .assign: "Assign"
        case .completeCorrectiveAction: "Report Corrective Action Done"
        case .verify: "Verify"
        case .reject: "Reject"
        case .reopen: "Reopen"
        case .close: "Close NCR"
        }
    }
}

/// What a step needs before it is taken: a site engineer and a date to
/// assign, a remark for the others, nothing to close.
private struct NcrStepSheet: View {
    let module: InspectionModule
    let kind: NcrSteps.Kind
    let ncr: Ncr?
    let take: (NcrDetailStore.Step) async -> Bool
    @Environment(\.dismiss) private var dismiss

    @State private var remarks = ""
    @State private var engineer: EmployeeOption?
    @State private var targetDate: CalendarDay?
    @State private var isWorking = false

    private var trimmed: String { remarks.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Reporting the work done, and rejecting it, say what happened; a
    /// remark on the rest is optional.
    private var needsRemark: Bool { kind == .completeCorrectiveAction || kind == .reject }

    private var isReady: Bool {
        switch kind {
        case .assign: engineer != nil
        case .close: true
        default: !needsRemark || !trimmed.isEmpty
        }
    }

    var body: some View {
        Form {
            switch kind {
            case .assign:
                NavigationLink {
                    EmployeePicker(title: "Site Engineer", people: module.people, selection: $engineer)
                } label: {
                    LabeledContent("Site engineer", value: engineer?.name ?? "Choose")
                }
                OptionalDayRow(title: "Target date", day: $targetDate)
            case .close:
                Text("Close \(ncr?.number ?? "this NCR")? It can be reopened later if the problem returns.")
            default:
                SwiftUI.Section {
                    TextField(needsRemark ? "Remark (required)" : "Remark", text: $remarks, axis: .vertical)
                        .lineLimit(3...8)
                } footer: {
                    switch kind {
                    case .completeCorrectiveAction: Text("Say what was done to put it right.")
                    case .reject: Text("Say why the corrective action is not acceptable.")
                    case .reopen: Text("Say what came back.")
                    default: EmptyView()
                    }
                }
            }
        }
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if engineer == nil, let id = ncr?.siteEngineerID, let name = ncr?.siteEngineerName {
                engineer = EmployeeOption(id: id, name: name)
            }
            if targetDate == nil { targetDate = ncr?.targetDate }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                if isWorking {
                    ProgressView()
                } else {
                    Button("Confirm") { Task { await confirm() } }.disabled(!isReady)
                }
            }
        }
    }

    private func confirm() async {
        let step: NcrDetailStore.Step
        switch kind {
        case .assign:
            guard let engineer else { return }
            step = .assign(siteEngineerID: engineer.id, targetDate: targetDate)
        case .completeCorrectiveAction: step = .completeCorrectiveAction(remarks: trimmed)
        case .verify: step = .verify(remarks: trimmed)
        case .reject: step = .reject(remarks: trimmed)
        case .reopen: step = .reopen(remarks: trimmed)
        case .close: step = .close
        }
        isWorking = true
        let done = await take(step)
        isWorking = false
        // On a refusal the sheet closes too, so the reason shows on the NCR.
        if !done { dismiss() }
    }
}

// MARK: - Raise

/// Raises an NCR from an inspection, or from one of its defects.
struct RaiseNcrView: View {
    let module: InspectionModule
    @State var draft: NcrDraft
    let created: (Ncr) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var engineer: EmployeeOption?
    @State private var showsProblems = false
    @State private var isSaving = false
    @State private var failure: String?

    var body: some View {
        Form {
            if let failure {
                Text(failure).foregroundStyle(Echno.destructive)
            }
            SwiftUI.Section {
                TextField("Title", text: $draft.title)
                if showsProblems, let problem = draft.problems["title"] { problemText(problem) }
                TextField("What does not meet the specification", text: $draft.description, axis: .vertical)
                    .lineLimit(3...8)
                if showsProblems, let problem = draft.problems["description"] { problemText(problem) }
            }
            SwiftUI.Section {
                Picker("Severity", selection: $draft.severity) {
                    Text("Not set").tag(DefectSeverity?.none)
                    ForEach(DefectSeverity.allCases) { Text($0.label).tag(Optional($0)) }
                }
                NavigationLink {
                    EmployeePicker(title: "Site Engineer", people: module.people, selection: $engineer)
                } label: {
                    LabeledContent("Site engineer", value: engineer?.name ?? "Optional")
                }
                OptionalDayRow(title: "Target date", day: $draft.targetDate)
            }
        }
        .navigationTitle("Raise NCR")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                if isSaving { ProgressView() } else { Button("Raise") { Task { await save() } } }
            }
        }
    }

    private func problemText(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(Echno.destructive)
    }

    private func save() async {
        guard draft.problems.isEmpty else {
            showsProblems = true
            return
        }
        draft.siteEngineerID = engineer?.id
        isSaving = true
        defer { isSaving = false }
        do {
            created(try await module.ncrWork.create(draft))
        } catch {
            failure = inspectionMessage(error)
        }
    }
}
