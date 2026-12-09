import SwiftData
import SwiftUI

/// Adds something eaten, or fixes it. Foods entered before are offered while typing.
struct FoodEditor: View {
    /// Nil adds a new one, on `day` at the time it is now.
    let food: FoodEntry?
    let day: Date

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var foods: [FoodEntry]
    @FocusState private var nameFocused: Bool

    @State private var name: String
    @State private var gramsText: String
    @State private var caloriesText: String
    @State private var proteinText: String
    @State private var date: Date
    @State private var failure: String?

    private static let suggestionLimit = 6

    init(food: FoodEntry?, day: Date) {
        self.food = food
        self.day = day
        _name = State(initialValue: food?.name ?? "")
        _gramsText = State(initialValue: NumberText.of(food?.grams))
        _caloriesText = State(initialValue: NumberText.of(food?.calories))
        _proteinText = State(initialValue: NumberText.of(food?.protein))
        _date = State(initialValue: food?.date ?? .now)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SheetHeader(title: food == nil ? "New food" : "Food")
                TextField("What did you eat?", text: $name, axis: .vertical)
                    .focused($nameFocused)
                    .font(Theme.grotesk(28, relativeTo: .title))
                    .padding(16)
                    .background(Theme.pink)
                    .overlay { CropMarks().stroke(Theme.ink, lineWidth: Theme.hairline).padding(6) }
                HStack(spacing: 16) {
                    LabeledLine(title: "Grams") {
                        TextField("0", text: $gramsText)
                            .keyboardType(.decimalPad)
                            .accessibilityLabel("Grams eaten, optional")
                    }
                    LabeledLine(title: "Calories") {
                        TextField("0", text: $caloriesText)
                            .keyboardType(.numberPad)
                            .accessibilityLabel("Calories, optional")
                    }
                    LabeledLine(title: "Protein g") {
                        TextField("0", text: $proteinText)
                            .keyboardType(.decimalPad)
                            .accessibilityLabel("Protein in grams, optional")
                    }
                }
                Footnote("All optional. Just the grams is fine.")
                if food != nil {
                    LabeledLine(title: "Time") {
                        DatePicker("Time", selection: $date)
                            .labelsHidden()
                    }
                }
                if food == nil && !suggestions.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionLabel(title: "Eaten before")
                        ForEach(suggestions, id: \.name) { suggestion in
                            Button { use(suggestion) } label: {
                                SuggestionRow(food: suggestion)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(Theme.margin)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(food == nil ? "Add food" : "Save", action: save)
                .buttonStyle(BlockButtonStyle())
                .disabled(trimmedName.isEmpty)
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .font(Theme.text())
        .tint(Theme.ink)
        .onAppear {
            if food == nil { nameFocused = true }
        }
        .alert("Could not save", isPresented: .constant(failure != nil)) {
            Button("OK") { failure = nil }
        } message: {
            Text(failure ?? "")
        }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var suggestions: [FoodLine] {
        FoodSuggestions.matching(name, in: foods.map(\.line), limit: Self.suggestionLimit)
    }

    private func use(_ suggestion: FoodLine) {
        name = suggestion.name
        gramsText = NumberText.of(suggestion.grams)
        caloriesText = NumberText.of(suggestion.calories)
        proteinText = NumberText.of(suggestion.protein)
        nameFocused = false
    }

    private func save() {
        let calories = NumberText.whole(caloriesText)
        let protein = AmountParser.parse(proteinText)
        let grams = AmountParser.parse(gramsText)
        if let food {
            food.name = trimmedName
            food.calories = calories
            food.protein = protein
            food.grams = grams
            food.date = date
        } else {
            let added = FoodEntry(date: timeOnDay, name: trimmedName, calories: calories, protein: protein)
            added.grams = grams
            modelContext.insert(added)
        }
        do {
            try modelContext.save()
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }

    /// The time it is now, on the day shown.
    private var timeOnDay: Date {
        let calendar = Calendar.current
        let now = calendar.dateComponents([.hour, .minute, .second], from: .now)
        return calendar.date(
            bySettingHour: now.hour ?? 0, minute: now.minute ?? 0, second: now.second ?? 0, of: day
        ) ?? day
    }
}

private struct SuggestionRow: View {
    let food: FoodLine

    var body: some View {
        HStack {
            Text(food.name)
                .font(Theme.grotesk(16))
            Spacer()
            Text(food.amounts)
                .font(Theme.mono())
                .foregroundStyle(Theme.quiet)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.mist).frame(height: Theme.hairline) }
        .contentShape(Rectangle())
    }
}

/// Logs the body weight as it is now.
struct WeightEditor: View {
    let latest: Decimal?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SheetHeader(title: "Body weight")
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                TextField(latest.map { NumberText.of($0) } ?? "0", text: $text)
                    .keyboardType(.decimalPad)
                    .focused($focused)
                    .headline(72)
                    .accessibilityLabel("Body weight in kilograms")
                Text("kg")
                    .font(Theme.mono(14))
            }
            .padding(16)
            .background(Theme.pink)
            .overlay { CropMarks().stroke(Theme.ink, lineWidth: Theme.hairline).padding(6) }
            if let failure { Footnote(failure) }
            Spacer()
        }
        .padding(Theme.margin)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Save", action: save)
                .buttonStyle(BlockButtonStyle())
                .disabled((kilograms ?? 0) <= 0)
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .onAppear { focused = true }
    }

    private var kilograms: Decimal? { AmountParser.parse(text) }

    private func save() {
        guard let kilograms else { return }
        modelContext.insert(BodyWeight(date: .now, kilograms: kilograms))
        do {
            try modelContext.save()
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
