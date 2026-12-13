import SwiftData
import SwiftUI

/// One session: tick each exercise, and change its numbers where they differ from last time. Each
/// exercise shows the best it was ever done with. Edit renames the session and changes its
/// exercises; on leaving, the user says whether that goes into the training or was for this time.
struct SessionView: View {
    /// How the screen is left: back to a list, or closed as a sheet.
    enum Leaving { case back, close }

    let session: TrainingSession
    var leaving = Leaving.back
    /// The training was renamed from the first name to the second.
    var renamed: (String, String) -> Void = { _, _ in }

    @Query(filter: #Predicate<SessionExercise> { $0.isDone }) private var doneExercises: [SessionExercise]
    @State private var shownHistory: ExerciseName?
    @State private var editing = false
    @State private var asking = false
    @State private var failure: String?
    @FocusState private var focus: ExerciseField?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    private struct ExerciseName: Identifiable {
        let id: String
    }

    var body: some View {
        @Bindable var session = session
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(session.date, format: .dateTime.weekday(.wide).day().month(.wide))
                            .font(Theme.mono(14))
                        Spacer()
                        Button(editing ? "Done" : "Edit") {
                            if editing { finishEditing() } else { startEditing() }
                        }
                        .font(Theme.grotesk(16))
                        .accessibilityHint(editing ? "Ends changing the name and exercises" : "Changes the name and exercises")
                    }
                    if editing {
                        TextField("Training name", text: $session.trainingName)
                            .headline(46)
                            .focused($focus, equals: .name(session.persistentModelID))
                            .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink).frame(height: Theme.hairline) }
                    } else {
                        Text(session.trainingName)
                            .headline(46)
                    }
                    Text("\(session.doneCount) of \(session.exercises.count) done")
                        .font(Theme.mono(13))
                    if let failure { Footnote(failure) }
                }
                .onPinkBlock()
                ForEach(session.orderedExercises) { exercise in
                    ExerciseRow(
                        exercise: exercise, earlierBest: ExerciseHistory.best(of: exercise.name, in: earlier),
                        editing: editing, focus: $focus,
                        showHistory: { shownHistory = ExerciseName(id: exercise.name) },
                        remove: { remove(exercise) }
                    )
                    .padding(.horizontal, Theme.margin)
                }
                if editing {
                    Button(action: addExercise) {
                        Label("Exercise", systemImage: "plus")
                            .font(Theme.grotesk(15))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .border(Theme.ink, width: Theme.hairline)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add an exercise")
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, 16)
                }
            }
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .font(Theme.text())
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(leaving == .back && mustAsk)
        .interactiveDismissDisabled(mustAsk)
        .toolbar {
            if leaving == .close {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: leave)
                }
            } else if mustAsk {
                ToolbarItem(placement: .navigation) {
                    Button(action: leave) {
                        Label("Back", systemImage: "chevron.left")
                            .labelStyle(.titleAndIcon)
                    }
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focus = nil }
            }
        }
        .confirmationDialog(
            "Save the changes to \(trainingName)?", isPresented: $asking, titleVisibility: .visible
        ) {
            Button("Save to training", action: saveToTraining)
            Button("Just this time", action: keepForThisTime)
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("You changed the name or the exercises of this session.")
        }
        .sheet(item: $shownHistory) { name in
            ExerciseHistoryView(name: name.id)
        }
        .onAppear {
            try? TrainingBook(context: modelContext).giveSets(to: session)
        }
    }
}

extension SessionView {
    private var book: TrainingBook { TrainingBook(context: modelContext) }

    /// The name of the training the session started from.
    private var trainingName: String {
        (try? book.training(of: session))?.name ?? session.trainingName
    }

    /// Leaving now would lose a choice: still editing, or changed and not yet asked.
    private var mustAsk: Bool {
        editing || ((try? book.hasUnsavedChanges(session)) ?? false)
    }

    private func startEditing() {
        session.plannedName = session.plannedName ?? session.trainingName
        editing = true
    }

    /// Tidies what was typed: names trimmed, exercises left without one removed, the order kept.
    private func finishEditing() {
        focus = nil
        editing = false
        session.trainingName = session.trainingName.trimmingCharacters(in: .whitespacesAndNewlines)
        if session.trainingName.isEmpty {
            session.trainingName = session.plannedName ?? "Training"
        }
        for exercise in session.orderedExercises {
            exercise.name = exercise.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if exercise.name.isEmpty { remove(exercise) }
        }
        for (order, exercise) in session.orderedExercises.enumerated() {
            exercise.sortOrder = order
        }
        // A change after "Just this time" is asked about again.
        session.changesKept = false
        save()
    }

    private func addExercise() {
        let order = (session.orderedExercises.last?.sortOrder ?? -1) + 1
        let exercise = SessionExercise(name: "", weight: nil, reps: nil, note: "", sortOrder: order)
        modelContext.insert(exercise)
        exercise.session = session
        book.addSet(SetLine(), order: 0, to: exercise)
        save()
        focus = .name(exercise.persistentModelID)
    }

    private func remove(_ exercise: SessionExercise) {
        session.exercises.removeAll { $0 === exercise }
        modelContext.delete(exercise)
        save()
    }

    private func leave() {
        if editing { finishEditing() }
        if (try? book.hasUnsavedChanges(session)) == true {
            asking = true
        } else {
            dismiss()
        }
    }

    private func saveToTraining() {
        do {
            guard let training = try book.training(of: session) else { return dismiss() }
            let oldName = training.name
            try book.saveChanges(of: session, to: training)
            if training.name != oldName { renamed(oldName, training.name) }
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }

    private func keepForThisTime() {
        session.changesKept = true
        save()
        dismiss()
    }

    private func save() {
        do {
            try modelContext.save()
        } catch {
            failure = error.localizedDescription
        }
    }
}

extension SessionView {
    /// What was done in the other sessions, so this one's numbers can beat it.
    private var earlier: [DoneExercise] {
        doneExercises.compactMap { exercise in
            guard exercise.session?.persistentModelID != session.persistentModelID else { return nil }
            return exercise.done
        }
    }
}

/// A field of a session that the keyboard can be in: a set's weight or reps, or a name.
enum ExerciseField: Hashable {
    enum Kind { case weight, reps }

    case number(set: PersistentIdentifier, kind: Kind)
    case name(PersistentIdentifier)
}

private struct ExerciseRow: View {
    let exercise: SessionExercise
    let earlierBest: ExerciseHistory.Best
    let editing: Bool
    var focus: FocusState<ExerciseField?>.Binding
    let showHistory: () -> Void
    let remove: () -> Void

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Button(action: toggle) {
                    TickBox(isOn: exercise.isDone)
                }
                .accessibilityLabel(exercise.name)
                .accessibilityValue(exercise.isDone ? "Done" : "Not done")
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        if editing {
                            @Bindable var exercise = exercise
                            TextField("Exercise", text: $exercise.name)
                                .font(Theme.grotesk(17))
                                .frame(minHeight: 34)
                                .focused(focus, equals: .name(exercise.persistentModelID))
                                .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink).frame(height: Theme.hairline) }
                            Button(action: remove) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 13, weight: .medium))
                                    .frame(width: 34, height: 34)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel("Remove \(exercise.name)")
                        } else {
                            Button(action: showHistory) {
                                Text(exercise.name)
                                    .font(Theme.grotesk(17))
                                    .multilineTextAlignment(.leading)
                                    .frame(minHeight: 34)
                            }
                            .accessibilityHint("Shows its history")
                            Spacer()
                            Text(exercise.sets.count == 1 ? "1 set" : "\(exercise.sets.count) sets")
                                .font(Theme.mono(11))
                                .foregroundStyle(Theme.quiet)
                        }
                    }
                    if !exercise.note.isEmpty {
                        Text(exercise.note)
                            .font(Theme.mono())
                            .foregroundStyle(Theme.quiet)
                    }
                    ForEach(Array(exercise.orderedSets.enumerated()), id: \.element.persistentModelID) { index, set in
                        SetRow(
                            set: set, number: index + 1, exerciseName: exercise.name, focus: focus,
                            canRemove: exercise.sets.count > 1, changed: numbersTyped
                        ) {
                            remove(set)
                        }
                    }
                    Button(action: addSet) {
                        Label("Set", systemImage: "plus")
                            .font(Theme.grotesk(13))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .border(Theme.ink, width: Theme.hairline)
                    }
                    .accessibilityLabel("Add a set to \(exercise.name)")
                    .padding(.vertical, 6)
                    bestLine
                }
            }
            .buttonStyle(.plain)
            Rectangle().fill(Theme.mist).frame(height: Theme.hairline)
        }
        .padding(.top, 16)
    }

    /// The best ever, counting this session once it is done, and a mark when this beats it.
    @ViewBuilder
    private var bestLine: some View {
        let sets = exercise.setLines
        let best = exercise.isDone ? earlierBest.including(sets) : earlierBest
        if !best.isEmpty {
            HStack(spacing: 8) {
                Text(Self.describe(best))
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.quiet)
                if exercise.isDone, !earlierBest.isEmpty, earlierBest.isBeaten(by: sets) {
                    Tag(text: "New best", foreground: Theme.ink, background: Theme.pink)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// "Best 80 kg · 12 reps", or the half that is known.
    private static func describe(_ best: ExerciseHistory.Best) -> String {
        let parts = [best.weight.map { "\(NumberText.of($0)) kg" }, best.reps.map { "\($0) reps" }].compactMap { $0 }
        return "Best " + parts.joined(separator: " · ")
    }

    /// Typing the numbers means the exercise was done. Saved at once, like a tick.
    private func numbersTyped() {
        exercise.takeTopSet()
        if !exercise.isDone && exercise.setLines.contains(where: { !$0.isEmpty }) {
            exercise.isDone = true
        }
        try? modelContext.save()
    }

    /// A new set starts as the one before it, which is usually how it goes.
    private func addSet() {
        let last = exercise.orderedSets.last
        let set = TrainingBook(context: modelContext).addSet(
            last?.line ?? SetLine(), order: (last?.sortOrder ?? -1) + 1, to: exercise
        )
        try? modelContext.save()
        focus.wrappedValue = .number(set: set.persistentModelID, kind: .reps)
    }

    private func remove(_ set: SessionSet) {
        exercise.sets.removeAll { $0 === set }
        modelContext.delete(set)
        numbersTyped()
    }

    private func toggle() {
        exercise.isDone.toggle()
        // Saved at once: a phone put away in the gym may close the app before it saves by itself.
        try? modelContext.save()
    }
}

/// One set: its number, its weight and reps, and the way to remove it.
private struct SetRow: View {
    let set: SessionSet
    let number: Int
    let exerciseName: String
    var focus: FocusState<ExerciseField?>.Binding
    let canRemove: Bool
    let changed: () -> Void
    let remove: () -> Void

    @State private var weightText: String
    @State private var repsText: String

    init(
        set: SessionSet, number: Int, exerciseName: String, focus: FocusState<ExerciseField?>.Binding,
        canRemove: Bool, changed: @escaping () -> Void, remove: @escaping () -> Void
    ) {
        self.set = set
        self.number = number
        self.exerciseName = exerciseName
        self.focus = focus
        self.canRemove = canRemove
        self.changed = changed
        self.remove = remove
        _weightText = State(initialValue: NumberText.of(set.weight))
        _repsText = State(initialValue: NumberText.of(set.reps))
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text("\(number)")
                .font(Theme.mono(12))
                .foregroundStyle(Theme.quiet)
                .frame(width: 14, alignment: .leading)
            field($weightText, unit: "kg", kind: .weight)
            field($repsText, unit: "reps", kind: .reps)
            Spacer()
            if canRemove {
                Button(action: remove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.quiet)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Remove set \(number) of \(exerciseName)")
            }
        }
        .onChange(of: weightText) {
            set.weight = AmountParser.parse(weightText)
            changed()
        }
        .onChange(of: repsText) {
            set.reps = NumberText.whole(repsText)
            changed()
        }
    }

    private func field(_ text: Binding<String>, unit: String, kind: ExerciseField.Kind) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            TextField("0", text: text)
                .keyboardType(kind == .weight ? .decimalPad : .numberPad)
                .focused(focus, equals: .number(set: set.persistentModelID, kind: kind))
                .font(Theme.mono(18))
                .frame(width: 56)
                .padding(.vertical, 4)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink).frame(height: Theme.hairline) }
                .accessibilityLabel("\(exerciseName), set \(number), \(unit)")
            Text(unit)
                .font(Theme.mono())
                .foregroundStyle(Theme.quiet)
        }
    }
}
