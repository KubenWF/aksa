import SwiftData
import SwiftUI

/// Makes a training, or changes its name and exercises.
struct TrainingEditor: View {
    /// Nil makes a new training.
    let training: Training?
    let nextSortOrder: Int

    private struct Draft: Identifiable {
        let id = UUID()
        var name = ""
        var weightText = ""
        var repsText = ""
        var note = ""
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var trainings: [Training]

    @State private var name: String
    @State private var drafts: [Draft]
    @State private var askingToDelete = false
    @State private var failure: String?

    init(training: Training?, nextSortOrder: Int) {
        self.training = training
        self.nextSortOrder = nextSortOrder
        _name = State(initialValue: training?.name ?? "")
        let drafts = training?.orderedExercises.map {
            Draft(name: $0.name, weightText: NumberText.of($0.weight), repsText: NumberText.of($0.reps), note: $0.note)
        }
        _drafts = State(initialValue: drafts ?? [Draft()])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .font(Theme.grotesk(20))
                } footer: {
                    if isNameTaken { Footnote("Another training has this name.") }
                }
                Section {
                    ForEach($drafts) { $draft in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Exercise", text: $draft.name)
                                .font(Theme.grotesk(16))
                            HStack {
                                TextField("kg", text: $draft.weightText)
                                    .keyboardType(.decimalPad)
                                TextField("reps", text: $draft.repsText)
                                    .keyboardType(.numberPad)
                            }
                            TextField("Note", text: $draft.note)
                        }
                        .font(Theme.mono(14))
                        .padding(.vertical, 4)
                    }
                    .onMove { drafts.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { drafts.remove(atOffsets: $0) }
                    Button("Add exercise", systemImage: "plus") { drafts.append(Draft()) }
                } header: {
                    SectionLabel(title: "Exercises")
                } footer: {
                    Footnote("The numbers are for the first time. After that a session starts from what you did last.")
                }
                if training != nil {
                    Section {
                        Button("Delete training", role: .destructive) { askingToDelete = true }
                    } footer: {
                        Footnote("Sessions already done are kept.")
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .formOnPaper()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(training == nil ? "New training" : "Training")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(trimmed(name).isEmpty || isNameTaken)
                }
            }
            .confirmationDialog("Delete this training?", isPresented: $askingToDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive, action: delete)
            }
            .alert("Could not save", isPresented: .constant(failure != nil)) {
                Button("OK") { failure = nil }
            } message: {
                Text(failure ?? "")
            }
        }
        .tint(Theme.ink)
    }

    /// Sessions and backups know a training by its name.
    private var isNameTaken: Bool {
        trainings.contains { $0 !== training && NameKey.of($0.name) == NameKey.of(name) }
    }

    private func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() {
        let saved = training ?? Training(name: "", sortOrder: nextSortOrder)
        if training == nil { modelContext.insert(saved) }
        saved.name = trimmed(name)
        for exercise in saved.exercises { modelContext.delete(exercise) }
        for (index, draft) in drafts.filter({ !trimmed($0.name).isEmpty }).enumerated() {
            let exercise = PlannedExercise(
                name: trimmed(draft.name),
                weight: AmountParser.parse(draft.weightText),
                reps: NumberText.whole(draft.repsText),
                note: trimmed(draft.note),
                sortOrder: index
            )
            modelContext.insert(exercise)
            exercise.training = saved
        }
        finish()
    }

    private func delete() {
        if let training { modelContext.delete(training) }
        finish()
    }

    private func finish() {
        do {
            try modelContext.save()
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
