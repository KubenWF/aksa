import SwiftData
import SwiftUI

/// Adds something eaten, or fixes it. While the name is typed, foods eaten before and foods of the
/// list that comes with Aksa are offered; with the grams, calories and protein are worked out
/// until the user types their own.
struct FoodEditor: View {
    /// Nil adds a new one, on `day` at the time it is now.
    let food: FoodEntry?
    let day: Date

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var foods: [FoodEntry]
    @FocusState private var nameFocused: Bool
    @FocusState private var gramsFocused: Bool

    @State private var name: String
    @State private var gramsText: String
    @State private var caloriesText: String
    @State private var proteinText: String
    @State private var date: Date
    @State private var failure: String?
    /// Filled in from the food's values until the user types in the field.
    @State private var caloriesWorkedOut: Bool
    @State private var proteinWorkedOut: Bool

    private static let suggestionLimit = 6
    private static let matchLimit = 8

    init(food: FoodEntry?, day: Date) {
        self.food = food
        self.day = day
        _name = State(initialValue: food?.name ?? "")
        _gramsText = State(initialValue: NumberText.of(food?.grams))
        _caloriesText = State(initialValue: NumberText.of(food?.calories))
        _proteinText = State(initialValue: NumberText.of(food?.protein))
        _date = State(initialValue: food?.date ?? .now)
        _caloriesWorkedOut = State(initialValue: food?.calories == nil)
        _proteinWorkedOut = State(initialValue: food?.protein == nil)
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
                if showsMatches {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(matches, id: \.name) { option in
                            Button { pick(option) } label: {
                                MatchRow(option: option)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                HStack(spacing: 16) {
                    LabeledLine(title: "Grams") {
                        TextField("0", text: $gramsText)
                            .keyboardType(.decimalPad)
                            .focused($gramsFocused)
                            .accessibilityLabel("Grams eaten, optional")
                    }
                    LabeledLine(title: caloriesWorkedOut && !caloriesText.isEmpty ? "Calories ≈" : "Calories") {
                        TextField("0", text: typed($caloriesText, workedOut: $caloriesWorkedOut))
                            .keyboardType(.numberPad)
                            .accessibilityLabel("Calories, optional")
                    }
                    LabeledLine(title: proteinWorkedOut && !proteinText.isEmpty ? "Protein g ≈" : "Protein g") {
                        TextField("0", text: typed($proteinText, workedOut: $proteinWorkedOut))
                            .keyboardType(.decimalPad)
                            .accessibilityLabel("Protein in grams, optional")
                    }
                }
                if let per100 {
                    Footnote("\(Self.describe(per100)) in 100 g. Type your own numbers to change them.")
                } else {
                    Footnote("All optional. Just the grams is fine.")
                }
                if food != nil {
                    LabeledLine(title: "Time") {
                        DatePicker("Time", selection: $date)
                            .labelsHidden()
                    }
                }
                if food == nil && trimmedName.isEmpty && !suggestions.isEmpty {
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
        .onChange(of: name) { workOutNumbers() }
        .onChange(of: gramsText) { workOutNumbers() }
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

    /// What was eaten before, not counting the food being changed.
    private var eatenBefore: [FoodLine] {
        foods.filter { $0.persistentModelID != food?.persistentModelID }.map(\.line)
    }

    /// The foods that fit the name typed: eaten before first, then the list's.
    private var matches: [FoodOption] {
        let eaten = FoodSuggestions.matching(name, in: eatenBefore, limit: Self.matchLimit).map(FoodOption.eaten)
        let known = Set(eaten.map { NameKey.of($0.name) })
        let listed = FoodCatalog.bundled.matching(name, limit: Self.matchLimit)
            .filter { !known.contains(NameKey.of($0.name)) }
            .map(FoodOption.listed)
        return Array((eaten + listed).prefix(Self.matchLimit))
    }

    /// While the name is being typed, and is not yet one of the matches.
    private var showsMatches: Bool {
        nameFocused && !trimmedName.isEmpty && !matches.contains { NameKey.of($0.name) == NameKey.of(name) }
    }

    private var per100: Nutrition? {
        FoodNutrition.per100(of: name, eaten: eatenBefore, catalog: .bundled)
    }

    private func pick(_ option: FoodOption) {
        name = option.name
        if case let .eaten(line) = option, gramsText.isEmpty {
            gramsText = NumberText.of(line.grams)
        }
        nameFocused = false
        gramsFocused = gramsText.isEmpty
    }

    /// A field the user types in stops being worked out; emptied, it is worked out again.
    private func typed(_ text: Binding<String>, workedOut: Binding<Bool>) -> Binding<String> {
        Binding {
            text.wrappedValue
        } set: { value in
            text.wrappedValue = value
            workedOut.wrappedValue = value.trimmingCharacters(in: .whitespaces).isEmpty
            if workedOut.wrappedValue { workOutNumbers() }
        }
    }

    /// Calories and protein for the grams typed, in the fields the user has not typed in.
    private func workOutNumbers() {
        let portion = AmountParser.parse(gramsText).flatMap { grams in
            grams > 0 ? per100?.scaled(toGrams: grams) : nil
        }
        if caloriesWorkedOut { caloriesText = portion.map { String($0.calories) } ?? "" }
        if proteinWorkedOut { proteinText = NumberText.of(portion?.protein) }
    }

    private static func describe(_ nutrition: Nutrition) -> String {
        let calories = "\(NumberText.of(nutrition.calories.rounded())) kcal"
        guard let protein = nutrition.protein else { return calories }
        return "\(calories) · \(NumberText.of(protein.rounded(places: 1))) g protein"
    }

    /// A usual food, with the grams of last time; its numbers are worked out from them.
    private func use(_ suggestion: FoodLine) {
        name = suggestion.name
        gramsText = NumberText.of(suggestion.grams)
        caloriesWorkedOut = true
        proteinWorkedOut = true
        caloriesText = NumberText.of(suggestion.calories)
        proteinText = NumberText.of(suggestion.protein)
        nameFocused = false
        workOutNumbers()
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

/// A food offered while typing: one eaten before, or one of the list.
private enum FoodOption {
    case eaten(FoodLine)
    case listed(FoodMatch)

    var name: String {
        switch self {
        case let .eaten(line): line.name
        case let .listed(match): match.name
        }
    }
}

private struct MatchRow: View {
    let option: FoodOption

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(option.name)
                .font(Theme.grotesk(16))
                .multilineTextAlignment(.leading)
            Spacer(minLength: 12)
            Text(detail)
                .font(Theme.mono(11))
                .foregroundStyle(Theme.quiet)
                .lineLimit(1)
        }
        .padding(.vertical, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.mist).frame(height: Theme.hairline) }
        .contentShape(Rectangle())
    }

    private var detail: String {
        switch option {
        case let .eaten(line): line.amounts.isEmpty ? "eaten before" : line.amounts
        case let .listed(match): "\(NumberText.of(match.per100.calories)) kcal / 100 g"
        }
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
