import SwiftUI
import EchnoKit

/// Inspections & QA/QC, opened from the Menu: the organization's inspections
/// and its NCRs, each with a search and filters.
///
/// Reads the session's ``EchnoKit/InspectionModule``. Loads when it first
/// appears and whenever the organization changes; the session clears the
/// module on a switch, so the previous organization's records never show.
struct InspectionsView: View {

    /// The inspection that is open. Where it shows is ``MenuView``'s choice.
    @Binding var selection: InspectionRoute?
    @Binding var section: Section

    enum Section: String, CaseIterable, Identifiable {
        case inspections = "Inspections"
        case ncrs = "NCRs"
        var id: String { rawValue }
    }

    @Environment(InspectionModule.self) private var module
    @Environment(OrganizationStore.self) private var organizations
    @State private var showsCreate = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Echno.Space.lg) {
                Picker("Show", selection: $section) {
                    ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                switch section {
                case .inspections: InspectionListContent(selection: $selection)
                case .ncrs: NcrListContent()
                }
            }
            .padding(.horizontal, Echno.Space.xl)
            .padding(.top, Echno.Space.sm)
            .padding(.bottom, Echno.Space.xxl)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(Echno.background)
        .navigationTitle("Inspections & QA/QC")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if section == .inspections, module.access.can("inspections", "create") {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Inspection", systemImage: "plus") { showsCreate = true }
                }
            }
            if section == .ncrs {
                ToolbarItem(placement: .primaryAction) {
                    PDFButton(title: "Punch List", filename: "Punch list") {
                        try await module.ncrWork.punchList(inspection: nil)
                    }
                }
            }
        }
        .refreshable {
            await Task {
                switch section {
                case .inspections: await module.inspections.reload()
                case .ncrs: await module.ncrs.reload()
                }
            }.value
        }
        .task(id: organizations.selected?.id) {
            async let access: Void = module.access.load()
            async let list: Void = module.inspections.load()
            _ = await (access, list)
        }
        .onChange(of: section) { _, section in
            if section == .ncrs { Task { await module.ncrs.load() } }
        }
        .sheet(isPresented: $showsCreate) {
            NavigationStack {
                CreateInspectionView { created in
                    showsCreate = false
                    Task { await module.inspections.reload() }
                    _ = created
                }
            }
        }
    }
}

/// The inspection chosen from the list.
struct InspectionRoute: Hashable {
    let id: String
    let title: String
}

// MARK: - Inspections

/// The inspection list: search, status and category chips, more filters in a
/// sheet, and the cards, page by page.
private struct InspectionListContent: View {
    @Binding var selection: InspectionRoute?
    @Environment(InspectionModule.self) private var module
    @State private var searchText = ""
    @State private var showsFilters = false

    private static let loadAhead = 5

    private var store: InspectionListStore { module.inspections }

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.md) {
            InspectionSearchField(text: $searchText, prompt: "Search title, number or location")
            chips
                .padding(.horizontal, -Echno.Space.xl)
            if let total = store.totalCount, store.hasLoaded {
                Text(total == 1 ? "1 inspection" : "\(total) inspections")
                    .font(.footnote)
                    .foregroundStyle(Echno.mutedForeground)
            }
            if store.isLoading, store.hasLoaded { UpdatingIndicator() }
            content
        }
        // The page is made again when the window changes width; the search
        // goes on.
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
        .sheet(isPresented: $showsFilters) {
            NavigationStack {
                InspectionFilterSheet(filter: store.filter) { filter in
                    showsFilters = false
                    Task { await store.apply(filter) }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Echno.Space.sm) {
                let more = store.filter.activeCount - (store.filter.status == nil ? 0 : 1)
                InspectionChip(title: more > 0 ? "Filters (\(more))" : "Filters", isSelected: more > 0) {
                    showsFilters = true
                }
                InspectionChip(title: "All", isSelected: store.filter.status == nil) { setStatus(nil) }
                ForEach([InspectionStatus.scheduled, .inProgress, .completed, .failed], id: \.self) { status in
                    InspectionChip(title: status.label, tone: status.tone, isSelected: store.filter.status == status) {
                        setStatus(status)
                    }
                }
            }
            .padding(.horizontal, Echno.Space.xl)
        }
    }

    private func setStatus(_ status: InspectionStatus?) {
        var filter = store.filter
        filter.status = status
        Task { await store.apply(filter) }
    }

    @ViewBuilder
    private var content: some View {
        if store.items.isEmpty {
            if store.isLoading || (!store.hasLoaded && store.error == nil) {
                LoadingState().frame(minHeight: 240)
            } else if let error = store.error {
                ErrorState(title: "Couldn't Load the Inspections", message: inspectionMessage(error)) {
                    Task { await store.reload() }
                }
            } else if !store.filter.isEmpty {
                EmptyState(title: "No Matching Inspections", message: "No inspection matches these filters.")
            } else {
                EmptyState(title: "No Inspections Yet", message: "Inspections in this organization will appear here.")
            }
        } else {
            if store.error != nil, !store.isLoadingMore {
                Label("Couldn't refresh the inspections. Pull down to try again.", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(Echno.destructive)
            }
            LazyVStack(spacing: Echno.Space.md) {
                ForEach(Array(store.items.enumerated()), id: \.element.id) { index, inspection in
                    Button {
                        selection = InspectionRoute(id: inspection.id, title: inspection.title)
                    } label: {
                        InspectionCard(inspection: inspection)
                    }
                    .buttonStyle(.plain)
                    .pointerHighlight(.rect(cornerRadius: Echno.Radius.card))
                    .overlay {
                        if selection?.id == inspection.id {
                            RoundedRectangle(cornerRadius: Echno.Radius.card).stroke(Echno.primary, lineWidth: 2)
                        }
                    }
                    .accessibilityAddTraits(selection?.id == inspection.id ? .isSelected : [])
                    .onAppear {
                        if index >= store.items.count - Self.loadAhead { Task { await store.loadMore() } }
                    }
                }
                if store.isLoadingMore {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
    }
}

/// One inspection in the list: status, title, where and when, and its figures.
private struct InspectionCard: View {
    let inspection: InspectionSummary

    private var subtitle: String? {
        let parts = [inspection.projectName, inspection.location].compactMap { $0?.isEmpty == false ? $0 : nil }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.md) {
            HStack(spacing: Echno.Space.sm) {
                Tag(text: inspection.status.label, tone: inspection.status.tone)
                if let result = inspection.result, result != .pending {
                    Tag(text: result.label, tone: result.tone)
                }
                Spacer()
                Text(inspection.number)
                    .font(.caption.monospaced())
                    .foregroundStyle(Echno.mutedForeground)
            }
            VStack(alignment: .leading, spacing: Echno.Space.xs) {
                Text(inspection.title)
                    .font(.headline)
                    .foregroundStyle(Echno.foreground)
                    .multilineTextAlignment(.leading)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(Echno.mutedForeground)
                }
                Text(meta).font(.footnote).foregroundStyle(Echno.mutedForeground)
            }
            if inspection.totalCheckPoints > 0 {
                HStack {
                    InspectionFigure(value: "\(inspection.passedCheckPoints)/\(inspection.totalCheckPoints)", caption: "Passed")
                    InspectionFigure(
                        value: "\(inspection.failedCheckPoints)",
                        caption: "Failed",
                        tone: inspection.failedCheckPoints > 0 ? Echno.destructive : Echno.foreground
                    )
                    InspectionFigure(value: "\(inspection.defectsFound)", caption: "Defects")
                    InspectionFigure(value: "\(inspection.compliance)%", caption: "Compliance")
                }
            }
        }
        .padding(Echno.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .echnoCard()
        .accessibilityElement(children: .combine)
    }

    private var meta: String {
        var parts = [inspection.type.label]
        if let category = inspection.category { parts.append(category.label) }
        if let day = inspection.scheduledDate { parts.append(day.display) }
        if let inspector = inspection.inspectorName, !inspector.isEmpty { parts.append(inspector) }
        return parts.joined(separator: " · ")
    }
}

/// Result, category, type and a date range: the filters that do not fit as
/// chips.
private struct InspectionFilterSheet: View {
    @State var filter: InspectionFilter
    let apply: (InspectionFilter) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Picker("Status", selection: $filter.status) {
                Text("Any").tag(InspectionStatus?.none)
                ForEach(InspectionStatus.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
            }
            Picker("Result", selection: $filter.result) {
                Text("Any").tag(InspectionResult?.none)
                ForEach(InspectionResult.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
            }
            Picker("Category", selection: $filter.category) {
                Text("Any").tag(InspectionCategory?.none)
                ForEach(InspectionCategory.allCases) { Text($0.label).tag(Optional($0)) }
            }
            Picker("Type", selection: $filter.type) {
                Text("Any").tag(InspectionType?.none)
                ForEach(InspectionType.allCases) { Text($0.label).tag(Optional($0)) }
            }
            SwiftUI.Section("Scheduled") {
                OptionalDayRow(title: "From", day: $filter.from)
                OptionalDayRow(title: "To", day: $filter.to)
            }
        }
        .navigationTitle("Filters")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Apply") { apply(filter) } }
            ToolbarItem(placement: .bottomBar) {
                Button("Clear All") {
                    let search = filter.search
                    filter = InspectionFilter(search: search)
                }
            }
        }
    }
}

/// A day that may be left unset: a switch, and the date once it is on.
struct OptionalDayRow: View {
    let title: String
    @Binding var day: CalendarDay?

    var body: some View {
        Toggle(
            title,
            isOn: Binding(
                get: { day != nil },
                set: { day = $0 ? (day ?? CalendarDay(.now)) : nil }
            ))
        if let current = day {
            DatePicker(
                title,
                selection: Binding(get: { current.date() }, set: { day = CalendarDay($0) }),
                displayedComponents: .date
            )
            .labelsHidden()
        }
    }
}
