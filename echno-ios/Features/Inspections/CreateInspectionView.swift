import SwiftUI
import EchnoKit

/// A new inspection: what it is, where, when and by whom, and optionally its
/// checklist.
struct CreateInspectionView: View {
    let created: (Inspection) -> Void
    @Environment(InspectionModule.self) private var module
    @Environment(\.dismiss) private var dismiss

    @State private var draft = InspectionDraft()
    @State private var project: ProjectSummary?
    @State private var inspector: EmployeeOption?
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
                problem(.title)
                Picker("Type", selection: $draft.type) {
                    ForEach(InspectionType.allCases) { Text($0.label).tag($0) }
                }
                Picker("Category", selection: $draft.category) {
                    Text("Not set").tag(InspectionCategory?.none)
                    ForEach(InspectionCategory.allCases) { Text($0.label).tag(Optional($0)) }
                }
            }
            SwiftUI.Section {
                NavigationLink {
                    ProjectPicker(selection: $project)
                } label: {
                    LabeledContent("Project", value: project?.name ?? "Choose")
                }
                problem(.project)
                TextField("Location", text: $draft.location)
                TextField("Area inspected", text: $draft.areaInspected)
            }
            SwiftUI.Section {
                DatePicker(
                    "Scheduled",
                    selection: Binding(get: { draft.scheduledDate.date() }, set: { draft.scheduledDate = CalendarDay($0) }),
                    displayedComponents: .date
                )
                NavigationLink {
                    EmployeePicker(title: "Inspector", people: module.people, selection: $inspector)
                } label: {
                    LabeledContent("Inspector", value: inspector?.name ?? "Choose")
                }
                problem(.inspector)
            }
            SwiftUI.Section {
                ForEach($draft.checkPoints) { $line in
                    VStack(alignment: .leading, spacing: Echno.Space.xs) {
                        TextField("Check point", text: $line.checkPoint, axis: .vertical)
                        TextField("Section, such as Formwork", text: $line.category)
                            .font(.footnote)
                        Toggle("Photo required", isOn: $line.photosRequired)
                            .font(.footnote)
                    }
                }
                .onDelete { draft.checkPoints.remove(atOffsets: $0) }
                Button("Add Check Point", systemImage: "plus") {
                    let section = draft.checkPoints.last?.category ?? ""
                    draft.checkPoints.append(.init(category: section))
                }
            } header: {
                Text("Checklist")
            } footer: {
                Text("Optional. A check point left blank is skipped; one with no section is filed under General.")
            }
        }
        .navigationTitle("New Inspection")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                if isSaving { ProgressView() } else { Button("Create") { Task { await save() } } }
            }
        }
        .onChange(of: project) { _, project in draft.projectID = project?.id }
        .onChange(of: inspector) { _, inspector in draft.inspectorID = inspector?.id }
        .task {
            // The signed-in user inspects, unless someone else is chosen.
            await module.access.load()
            if inspector == nil, let me = module.access.employeeID {
                inspector = EmployeeOption(id: me, name: "You")
            }
        }
    }

    @ViewBuilder
    private func problem(_ field: InspectionDraft.Field) -> some View {
        if showsProblems, let text = draft.problems[field] {
            Text(text).font(.caption).foregroundStyle(Echno.destructive)
        }
    }

    private func save() async {
        guard draft.problems.isEmpty else {
            showsProblems = true
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            created(try await module.work.create(draft))
        } catch {
            failure = inspectionMessage(error)
        }
    }
}
