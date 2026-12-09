import SwiftData
import SwiftUI

/// One session: tick each exercise, and change its numbers where they differ from last time. Each
/// exercise shows the best it was ever done with.
struct SessionView: View {
    let session: TrainingSession

    @Query(filter: #Predicate<SessionExercise> { $0.isDone }) private var doneExercises: [SessionExercise]
    @State private var shownHistory: ExerciseName?
    @FocusState private var focus: ExerciseField?

    private struct ExerciseName: Identifiable {
        let id: String
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(session.date, format: .dateTime.weekday(.wide).day().month(.wide))
                        .font(Theme.mono(14))
                    Text(session.trainingName)
                        .headline(46)
                    Text("\(session.doneCount) of \(session.exercises.count) done")
                        .font(Theme.mono(13))
                }
                .onPinkBlock()
                ForEach(session.orderedExercises) { exercise in
                    ExerciseRow(exercise: exercise, earlierBest: ExerciseHistory.best(of: exercise.name, in: earlier), focus: $focus) {
                        shownHistory = ExerciseName(id: exercise.name)
                    }
                    .padding(.horizontal, Theme.margin)
                }
            }
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .font(Theme.text())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focus = nil }
            }
        }
        .sheet(item: $shownHistory) { name in
            ExerciseHistoryView(name: name.id)
        }
    }
}

extension SessionView {
    /// What was done in the other sessions, so this one's numbers can beat it.
    private var earlier: [DoneExercise] {
        doneExercises.compactMap { exercise in
            guard let other = exercise.session, other.persistentModelID != session.persistentModelID else { return nil }
            return DoneExercise(date: other.date, name: exercise.name, weight: exercise.weight, reps: exercise.reps)
        }
    }
}

/// A number field of one exercise.
struct ExerciseField: Hashable {
    enum Kind { case weight, reps }

    let exercise: PersistentIdentifier
    let kind: Kind
}

private struct ExerciseRow: View {
    let exercise: SessionExercise
    let earlierBest: ExerciseHistory.Best
    var focus: FocusState<ExerciseField?>.Binding
    let showHistory: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var weightText: String
    @State private var repsText: String

    init(
        exercise: SessionExercise, earlierBest: ExerciseHistory.Best,
        focus: FocusState<ExerciseField?>.Binding, showHistory: @escaping () -> Void
    ) {
        self.exercise = exercise
        self.earlierBest = earlierBest
        self.focus = focus
        self.showHistory = showHistory
        _weightText = State(initialValue: NumberText.of(exercise.weight))
        _repsText = State(initialValue: NumberText.of(exercise.reps))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Button(action: toggle) {
                    TickBox(isOn: exercise.isDone)
                }
                .accessibilityLabel(exercise.name)
                .accessibilityValue(exercise.isDone ? "Done" : "Not done")
                VStack(alignment: .leading, spacing: 4) {
                    Button(action: showHistory) {
                        Text(exercise.name)
                            .font(Theme.grotesk(17))
                            .multilineTextAlignment(.leading)
                            .frame(minHeight: 34)
                    }
                    .accessibilityHint("Shows its history")
                    if !exercise.note.isEmpty {
                        Text(exercise.note)
                            .font(Theme.mono())
                            .foregroundStyle(Theme.quiet)
                    }
                    HStack(spacing: 20) {
                        number($weightText, unit: "kg", kind: .weight)
                        number($repsText, unit: "reps", kind: .reps)
                        Spacer()
                    }
                    .padding(.top, 4)
                    bestLine
                }
            }
            .buttonStyle(.plain)
            Rectangle().fill(Theme.mist).frame(height: Theme.hairline)
        }
        .padding(.top, 16)
        .onChange(of: weightText) {
            exercise.weight = AmountParser.parse(weightText)
            numbersTyped()
        }
        .onChange(of: repsText) {
            exercise.reps = NumberText.whole(repsText)
            numbersTyped()
        }
    }

    /// The best ever, counting this session once it is done, and a mark when this beats it.
    @ViewBuilder
    private var bestLine: some View {
        let best = exercise.isDone ? earlierBest.including(weight: exercise.weight, reps: exercise.reps) : earlierBest
        if !best.isEmpty {
            HStack(spacing: 8) {
                Text(Self.describe(best))
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.quiet)
                if exercise.isDone, !earlierBest.isEmpty, earlierBest.isBeaten(weight: exercise.weight, reps: exercise.reps) {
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
        if !exercise.isDone && (exercise.weight != nil || exercise.reps != nil) {
            exercise.isDone = true
        }
        try? modelContext.save()
    }

    private func number(_ text: Binding<String>, unit: String, kind: ExerciseField.Kind) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            TextField("0", text: text)
                .keyboardType(kind == .weight ? .decimalPad : .numberPad)
                .focused(focus, equals: ExerciseField(exercise: exercise.persistentModelID, kind: kind))
                .font(Theme.mono(18))
                .frame(width: 64)
                .padding(.vertical, 6)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink).frame(height: Theme.hairline) }
                .accessibilityLabel("\(exercise.name), \(unit)")
            Text(unit)
                .font(Theme.mono())
                .foregroundStyle(Theme.quiet)
        }
    }

    private func toggle() {
        exercise.isDone.toggle()
        // Saved at once: a phone put away in the gym may close the app before it saves by itself.
        try? modelContext.save()
    }
}
