import SwiftData
import SwiftUI

/// Today's session, the trainings to start one from, and the sessions done before.
struct TrainingView: View {
    @Binding var path: [TrainingSession]

    @Query(sort: \Training.sortOrder) private var trainings: [Training]
    @Query(sort: \TrainingSession.date, order: .reverse) private var sessions: [TrainingSession]
    @Environment(\.modelContext) private var modelContext
    @State private var edited: Training?
    @State private var adding = false
    @State private var failure: String?

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                ScreenHeader(title: "Training") {
                    Button { adding = true } label: {
                        Text("New").underlinedLink()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("New training")
                }
                list
            }
            .background(Theme.paper)
            .foregroundStyle(Theme.ink)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: TrainingSession.self) { session in
                SessionView(session: session)
            }
        }
        .sheet(item: $edited) { training in
            TrainingEditor(training: training, nextSortOrder: nextSortOrder)
        }
        .sheet(isPresented: $adding) {
            TrainingEditor(training: nil, nextSortOrder: nextSortOrder)
        }
        .alert("Could not start", isPresented: .constant(failure != nil)) {
            Button("OK") { failure = nil }
        } message: {
            Text(failure ?? "")
        }
    }

    private var list: some View {
        List {
            ForEach(todaysSessions) { session in
                Button { path = [session] } label: {
                    TodayBlock(session: session)
                }
                .buttonStyle(.plain)
                .blockRow()
            }
            .onDelete { offsets in
                for index in offsets { modelContext.delete(todaysSessions[index]) }
            }
            if !trainings.isEmpty {
                Section {
                    ForEach(trainings) { training in
                        TrainingRow(
                            training: training,
                            lastDone: lastDone(training),
                            start: { start(training) },
                            edit: { edited = training }
                        )
                        .paperRow()
                    }
                } header: {
                    SectionLabel(title: "Tap to start").listHeaderInsets()
                }
            }
            if !pastSessions.isEmpty {
                Section {
                    ForEach(pastSessions) { session in
                        Button { path = [session] } label: {
                            PastSessionRow(session: session)
                        }
                        .buttonStyle(.plain)
                        .paperRow()
                    }
                    .onDelete { offsets in
                        for index in offsets { modelContext.delete(pastSessions[index]) }
                    }
                } header: {
                    SectionLabel(title: "Done before").listHeaderInsets()
                }
            }
        }
        .listStyle(.plain)
        .onPaper()
        .overlay {
            if trainings.isEmpty && sessions.isEmpty {
                EmptyNote("No trainings yet. Make one with New.")
            }
        }
    }

    private var todaysSessions: [TrainingSession] {
        sessions.filter { Calendar.current.isDateInToday($0.date) }
    }

    private var pastSessions: [TrainingSession] {
        sessions.filter { !Calendar.current.isDateInToday($0.date) }
    }

    private var nextSortOrder: Int {
        (trainings.map(\.sortOrder).max() ?? -1) + 1
    }

    private func lastDone(_ training: Training) -> Date? {
        sessions.first { $0.trainingName == training.name }?.date
    }

    private func start(_ training: Training) {
        do {
            path = [try TrainingBook(context: modelContext).start(training, now: .now)]
        } catch {
            failure = error.localizedDescription
        }
    }
}

private struct TodayBlock: View {
    let session: TrainingSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Tag(text: "Today", foreground: Theme.pink)
            Text(session.trainingName)
                .headline(46)
            Text("\(session.doneCount) of \(session.exercises.count) done")
                .font(Theme.mono(13))
        }
        .onPinkBlock()
        .contentShape(Rectangle())
    }
}

private struct TrainingRow: View {
    let training: Training
    let lastDone: Date?
    let start: () -> Void
    let edit: () -> Void

    var body: some View {
        HStack {
            Button(action: start) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(training.name)
                        .font(Theme.grotesk(18))
                    Text(detail)
                        .font(Theme.mono())
                        .foregroundStyle(Theme.quiet)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            Button(action: edit) {
                Text("Edit").underlinedLink()
            }
            .accessibilityLabel("Edit \(training.name)")
        }
        .buttonStyle(.plain)
    }

    private var detail: String {
        let count = training.exercises.count
        let exercises = count == 1 ? "1 exercise" : "\(count) exercises"
        guard let lastDone else { return exercises }
        return "\(exercises), last \(lastDone.formatted(.dateTime.day().month()))"
    }
}

private struct PastSessionRow: View {
    let session: TrainingSession

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(session.trainingName)
                    .font(Theme.grotesk(16))
                Text(session.date, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(Theme.mono())
                    .foregroundStyle(Theme.quiet)
            }
            Spacer()
            Text("\(session.doneCount)/\(session.exercises.count)")
                .font(Theme.mono(14))
        }
        .contentShape(Rectangle())
    }
}

/// Chooses the training to start, from the + button.
struct TrainingPicker: View {
    let started: (TrainingSession) -> Void

    @Query(sort: \Training.sortOrder) private var trainings: [Training]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: "Start training")
                if trainings.isEmpty {
                    EmptyNote("No trainings yet. Make one in Training with New.")
                }
                ForEach(trainings) { training in
                    Button { start(training) } label: {
                        Text(training.name)
                            .headline(30)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .border(Theme.ink, width: Theme.hairline)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if let failure {
                    Footnote(failure)
                }
            }
            .padding(Theme.margin)
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .presentationDetents([.medium, .large])
    }

    private func start(_ training: Training) {
        do {
            started(try TrainingBook(context: modelContext).start(training, now: .now))
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
