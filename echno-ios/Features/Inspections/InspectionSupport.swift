import SwiftUI
import PhotosUI
import UIKit
import EchnoKit

// Pieces the inspection screens share.

/// A search box: a magnifier, the text, and a button to clear it.
struct InspectionSearchField: View {
    @Binding var text: String
    let prompt: String

    var body: some View {
        HStack(spacing: Echno.Space.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Echno.mutedForeground)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Echno.mutedForeground)
                }
                .accessibilityLabel("Clear Search")
            }
        }
        .padding(.horizontal, Echno.Space.md)
        .frame(minHeight: Echno.Size.field)
        .background(Echno.track, in: RoundedRectangle(cornerRadius: Echno.Radius.control))
    }
}

/// A filter chip: filled when chosen, with a dot in its tone otherwise.
struct InspectionChip: View {
    let title: String
    var tone: Tone?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let tone, tone != .neutral, !isSelected {
                    StatusDot(tone: tone)
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(isSelected ? Echno.onPrimary : Echno.foreground)
            .padding(.horizontal, Echno.Space.md)
            .frame(minHeight: 36)
            .background(isSelected ? Echno.primary : Echno.card, in: Capsule())
            .overlay(Capsule().stroke(isSelected ? .clear : Echno.border, lineWidth: Echno.Size.hairline))
        }
        .buttonStyle(.plain)
        .pointerHighlight(.capsule)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A small figure with its caption, for the rows of figures on a card.
struct InspectionFigure: View {
    let value: String
    let caption: String
    var tone: Color = Echno.foreground

    var body: some View {
        VStack(alignment: .leading, spacing: Echno.Space.hairline) {
            Text(value)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tone)
            Text(caption)
                .font(.caption)
                .foregroundStyle(Echno.mutedForeground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension CalendarDay {
    /// The day as the screens show it: "25 Aug 2026".
    var display: String {
        date().formatted(.dateTime.day().month(.abbreviated).year())
    }
}

/// The message to show for a failure.
func inspectionMessage(_ error: (any Error)?) -> String {
    (error as? LocalizedError)?.errorDescription
        ?? "Echno could not be reached. Check your connection and try again."
}

// MARK: - Photos

/// Turns picked photos into uploads: JPEG, at most 2048 points on the long
/// side, so a site photo is a few hundred kilobytes and not a 12 MP original.
enum PhotoPreparation {
    static let longSide: CGFloat = 2048

    static func upload(from image: UIImage, index: Int = 0) -> PhotoUpload? {
        let scaled = resized(image)
        guard let data = scaled.jpegData(compressionQuality: 0.8) else { return nil }
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false))
            .replacingOccurrences(of: ":", with: "")
        return PhotoUpload(data: data, filename: "photo-\(stamp)-\(index + 1).jpg")
    }

    static func uploads(from items: [PhotosPickerItem]) async -> [PhotoUpload] {
        var uploads: [PhotoUpload] = []
        for (index, item) in items.enumerated() {
            guard let data = try? await item.loadTransferable(type: Data.self),
                let image = UIImage(data: data),
                let upload = upload(from: image, index: index)
            else { continue }
            uploads.append(upload)
        }
        return uploads
    }

    private static func resized(_ image: UIImage) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > longSide else { return image }
        let scale = longSide / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

/// Add Photo: the library, through the system picker, or the camera where
/// the device has one. Hands the prepared uploads to `add`.
struct AddPhotoMenu: View {
    var title = "Add Photo"
    let isBusy: Bool
    let add: ([PhotoUpload]) -> Void

    @State private var picked: [PhotosPickerItem] = []
    @State private var showsLibrary = false
    @State private var showsCamera = false

    var body: some View {
        Menu {
            Button("Choose from Library", systemImage: "photo.on.rectangle") { showsLibrary = true }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take Photo", systemImage: "camera") { showsCamera = true }
            }
        } label: {
            HStack(spacing: Echno.Space.xs) {
                if isBusy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "camera")
                }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Echno.primary)
            .frame(minHeight: 36)
        }
        .disabled(isBusy)
        .photosPicker(isPresented: $showsLibrary, selection: $picked, maxSelectionCount: 5, matching: .images)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task {
                let uploads = await PhotoPreparation.uploads(from: items)
                if !uploads.isEmpty { add(uploads) }
            }
        }
        .fullScreenCover(isPresented: $showsCamera) {
            CameraCapture { image in
                showsCamera = false
                if let image, let upload = PhotoPreparation.upload(from: image) { add([upload]) }
            }
            .ignoresSafeArea()
        }
    }
}

/// The system camera, answering the photo taken or `nil` when cancelled.
struct CameraCapture: UIViewControllerRepresentable {
    let done: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void

        init(done: @escaping (UIImage?) -> Void) { self.done = done }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            done(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}

/// A row of photo thumbnails, each opening full size; with a remove button
/// on each when `remove` is given.
struct PhotoStrip: View {
    let photos: [Inspection.Photo]
    var remove: ((Inspection.Photo) -> Void)?

    @State private var opened: Inspection.Photo?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Echno.Space.sm) {
                ForEach(photos) { photo in
                    Button {
                        opened = photo
                    } label: {
                        thumbnail(photo)
                    }
                    .buttonStyle(.plain)
                    .pointerHighlight(.rect(cornerRadius: Echno.Radius.tile))
                    .accessibilityLabel("Photo")
                    .overlay(alignment: .topTrailing) {
                        if let remove {
                            Button {
                                remove(photo)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, Echno.destructive)
                                    .font(.title3)
                            }
                            .offset(x: 6, y: -6)
                            .accessibilityLabel("Remove Photo")
                        }
                    }
                }
            }
            .padding(.top, Echno.Space.sm)
        }
        .sheet(item: $opened) { photo in
            NavigationStack {
                AsyncImage(url: photo.url) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    ProgressView()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { opened = nil } }
                }
            }
        }
    }

    private func thumbnail(_ photo: Inspection.Photo) -> some View {
        AsyncImage(url: photo.url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Image(systemName: "photo")
                .foregroundStyle(Echno.mutedForeground)
        }
        .frame(width: 64, height: 64)
        .background(Echno.track)
        .clipShape(RoundedRectangle(cornerRadius: Echno.Radius.tile))
    }
}

// MARK: - PDF

/// A PDF written to a temporary file, for the share sheet and Quick Look.
struct PreparedDocument: Identifiable {
    let id = UUID()
    let url: URL

    static func write(_ data: Data, named name: String) throws -> PreparedDocument {
        let safe = name.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe).pdf")
        try data.write(to: url, options: .atomic)
        return PreparedDocument(url: url)
    }
}

/// Downloads a PDF on tap and opens the share sheet with it, from which it
/// can be viewed, saved to Files or sent.
struct PDFButton: View {
    let title: String
    let filename: String
    let fetch: () async throws -> Data

    @State private var isLoading = false
    @State private var document: PreparedDocument?
    @State private var failure: String?

    var body: some View {
        Button {
            Task { await load() }
        } label: {
            HStack(spacing: Echno.Space.sm) {
                if isLoading { ProgressView().controlSize(.small) } else { Image(systemName: "doc.richtext") }
                Text(title)
            }
        }
        .disabled(isLoading)
        .sheet(item: $document) { document in
            ShareSheet(items: [document.url])
        }
        .alert("Couldn't Get the PDF", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            document = try PreparedDocument.write(try await fetch(), named: filename)
        } catch {
            failure = inspectionMessage(error)
        }
    }
}

/// The system share sheet.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

// MARK: - Pickers

/// Picks an employee: a searchable list from the backend's lookup.
struct EmployeePicker: View {
    let title: String
    let people: any AccessLoading
    @Binding var selection: EmployeeOption?
    @Environment(\.dismiss) private var dismiss

    @State private var search = ""
    @State private var options: [EmployeeOption] = []
    @State private var failure: String?
    @State private var isLoading = false

    var body: some View {
        List {
            if let failure {
                Text(failure).foregroundStyle(Echno.destructive)
            }
            ForEach(options) { option in
                Button {
                    selection = option
                    dismiss()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.name).foregroundStyle(Echno.foreground)
                            if let designation = option.designation {
                                Text(designation).font(.caption).foregroundStyle(Echno.mutedForeground)
                            }
                        }
                        Spacer()
                        if option.id == selection?.id {
                            Image(systemName: "checkmark").foregroundStyle(Echno.primary)
                        }
                    }
                }
            }
            if options.isEmpty, !isLoading, failure == nil {
                Text("No one matches.").foregroundStyle(Echno.mutedForeground)
            }
        }
        .overlay { if isLoading && options.isEmpty { ProgressView() } }
        .searchable(text: $search, prompt: "Search by name")
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: search) {
            if !search.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            isLoading = true
            defer { isLoading = false }
            do {
                options = try await people.employees(matching: search, limit: 50)
                failure = nil
            } catch {
                if !Task.isCancelled { failure = inspectionMessage(error) }
            }
        }
    }
}

/// Picks a project from the organization's projects, searchable.
struct ProjectPicker: View {
    @Binding var selection: ProjectSummary?
    @Environment(ProjectStore.self) private var projects
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        List {
            ForEach(projects.projects) { project in
                Button {
                    selection = project
                    dismiss()
                } label: {
                    HStack {
                        Text(project.name).foregroundStyle(Echno.foreground)
                        Spacer()
                        if project.id == selection?.id {
                            Image(systemName: "checkmark").foregroundStyle(Echno.primary)
                        }
                    }
                }
                .onAppear {
                    if project.id == projects.projects.last?.id { Task { await projects.loadMore() } }
                }
            }
            if let error = projects.error {
                Text(inspectionMessage(error)).foregroundStyle(Echno.destructive)
            }
        }
        .overlay { if projects.isLoading && projects.projects.isEmpty { ProgressView() } }
        .searchable(text: $search, prompt: "Search projects")
        .navigationTitle("Project")
        .navigationBarTitleDisplayMode(.inline)
        .task { await projects.load() }
        // The picker searches the session's project list, which the Projects
        // tab reads too; leave it unsearched.
        .onDisappear {
            if !projects.query.isEmpty { Task { await projects.search("") } }
        }
        .task(id: search) {
            guard search.trimmingCharacters(in: .whitespacesAndNewlines) != projects.query else { return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await projects.search(search)
        }
    }
}
