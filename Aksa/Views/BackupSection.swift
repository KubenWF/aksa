import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Saves everything to a CSV file, and restores from one.
struct BackupSection: View {
    @Environment(\.modelContext) private var modelContext
    @State private var document: BackupDocument?
    @State private var exporting = false
    @State private var choosingFile = false
    @State private var fileToRestore: String?
    @State private var askingToRestore = false
    @State private var message: String?

    var body: some View {
        Section {
            Button("Save a backup", systemImage: "square.and.arrow.up", action: export)
                .fileExporter(
                    isPresented: $exporting,
                    document: document,
                    contentType: .commaSeparatedText,
                    defaultFilename: "Aksa \(Date.now.formatted(.iso8601.year().month().day()))"
                ) { result in
                    switch result {
                    case .success: message = "Backup saved."
                    case .failure(let error): message = error.localizedDescription
                    }
                }
            Button("Restore from a backup", systemImage: "square.and.arrow.down") { choosingFile = true }
                .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                    read(result)
                }
                .confirmationDialog("Restore this backup?", isPresented: $askingToRestore, titleVisibility: .visible) {
                    Button("Restore", action: restore)
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Whatever is missing is added. Categories, budgets and currency take the backup's values.")
                }
        } header: {
            SectionLabel(title: "Backup")
        } footer: {
            Footnote("A CSV file with everything in Aksa. Deleting the app deletes its data, so keep a backup outside the phone, such as in iCloud Drive.")
        }
        .alert(message ?? "", isPresented: .constant(message != nil)) {
            Button("OK") { message = nil }
        }
    }

    private func export() {
        do {
            document = BackupDocument(text: try Backup(context: modelContext).export())
            exporting = true
        } catch {
            message = error.localizedDescription
        }
    }

    private func read(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let opened = url.startAccessingSecurityScopedResource()
            defer { if opened { url.stopAccessingSecurityScopedResource() } }
            fileToRestore = try String(contentsOf: url, encoding: .utf8)
            askingToRestore = true
        } catch {
            message = error.localizedDescription
        }
    }

    private func restore() {
        guard let fileToRestore else { return }
        do {
            let restored = try Backup(context: modelContext).restore(fileToRestore)
            try SubscriptionBook(context: modelContext).recordDue(now: .now)
            RenewalReminders.reschedule(try modelContext.fetch(FetchDescriptor<Subscription>()))
            message = """
            Payments added: \(restored.payments). Subscriptions: \(restored.subscriptions). \
            Trainings: \(restored.trainings). Sessions: \(restored.sessions). \
            Foods: \(restored.foods). Weights: \(restored.weights).
            """
        } catch {
            message = error.localizedDescription
        }
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }

    let text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, let text = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.text = text
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
