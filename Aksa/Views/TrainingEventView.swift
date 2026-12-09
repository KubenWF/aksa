import SwiftData
import SwiftUI

/// A Training event from the calendar, opened straight into its session to tick and log as in
/// Training. The session starts from the numbers last done.
struct TrainingEventView: View {
    let event: CalendarEvent
    /// The event was changed or deleted in Google.
    let changed: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Training.sortOrder) private var trainings: [Training]
    @State private var session: TrainingSession?
    @State private var editingEvent = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Group {
                if let session {
                    SessionView(session: session)
                } else {
                    unavailable
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit event") { editingEvent = true }
                }
            }
        }
        .tint(Theme.ink)
        .onAppear(perform: open)
        .sheet(isPresented: $editingEvent) {
            EventEditor(draft: EventDraft(event: event, calendar: .current), event: event) {
                changed()
                dismiss()
            }
        }
    }

    private var training: Training? {
        trainings.first { $0.name == event.trainingName }
    }

    /// Shown only when the session cannot be opened.
    private var unavailable: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(event.trainingName ?? event.title)
                .headline(40)
            if training == nil {
                EmptyNote("\(event.trainingName ?? "This training") is no longer in your trainings. Pick another with Edit event.")
            }
            if let failure {
                Footnote(failure)
            }
            Spacer()
        }
        .padding(Theme.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
    }

    /// The session started from this event, or a new one, so the numbers can be typed at once.
    private func open() {
        let book = TrainingBook(context: modelContext)
        do {
            if let linked = try book.linkedSession(eventID: event.id) {
                session = linked
            } else if let training {
                session = try book.session(for: event, training: training)
            }
        } catch {
            failure = error.localizedDescription
        }
    }
}
