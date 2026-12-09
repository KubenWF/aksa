import SwiftData
import SwiftUI

/// What was eaten on one day, and the body weight over time.
struct DietView: View {
    @Binding var day: Date

    @Query(sort: \FoodEntry.date) private var foods: [FoodEntry]
    @Query(sort: \BodyWeight.date, order: .reverse) private var weights: [BodyWeight]
    @Environment(\.modelContext) private var modelContext
    @State private var edited: FoodEntry?
    @State private var loggingWeight = false

    private let calendar = Calendar.current
    private static let weightsListed = 5
    private static let chartHeight: CGFloat = 140

    var body: some View {
        List {
            dayBlock.blockRow()
            Section {
                if todaysFoods.isEmpty {
                    Text("Nothing eaten yet. Add it with +.")
                        .foregroundStyle(Theme.quiet)
                        .paperRow()
                }
                ForEach(todaysFoods) { food in
                    Button { edited = food } label: {
                        FoodRow(food: food)
                    }
                    .buttonStyle(.plain)
                    .paperRow()
                }
                .onDelete { offsets in
                    for index in offsets { modelContext.delete(todaysFoods[index]) }
                }
            } header: {
                SectionLabel(title: "Eaten").listHeaderInsets()
            }
            weightSection
        }
        .listStyle(.plain)
        .onPaper()
        .foregroundStyle(Theme.ink)
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear
                .frame(height: 0)
                .background(Theme.pink.ignoresSafeArea(edges: .top))
        }
        .sheet(item: $edited) { food in
            FoodEditor(food: food, day: day)
        }
        .sheet(isPresented: $loggingWeight) {
            WeightEditor(latest: weights.first?.kilograms)
        }
    }

    private var dayBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(Theme.mono(14))
                Spacer()
                StepArrows(unit: "day", canGoForward: !calendar.isDateInToday(day), step: step)
            }
            Tag(text: calendar.isDateInToday(day) ? "Today" : "Eaten", foreground: Theme.pink)
            Text("\(totals.calories.formatted()) kcal")
                .headline(64)
            Text("\(NumberText.of(totals.protein)) g protein")
                .font(Theme.mono(13))
        }
        .onPinkBlock()
    }

    private var weightSection: some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                if let latest = weights.first {
                    Text("\(NumberText.of(latest.kilograms)) kg")
                        .headline(36)
                } else {
                    Text("Not logged yet.")
                        .foregroundStyle(Theme.quiet)
                }
                Spacer()
                Button { loggingWeight = true } label: {
                    Text("Log weight").underlinedLink()
                }
                .buttonStyle(.plain)
            }
            .paperRow()
            if weights.count > 1 {
                TrendChart(points: weights.reversed().map { TrendChart.Point(date: $0.date, value: $0.kilograms) })
                    .frame(height: Self.chartHeight)
                    .paperRow()
            }
            ForEach(listedWeights) { weight in
                HStack {
                    Text(weight.date, format: .dateTime.day().month(.wide).year())
                    Spacer()
                    Text("\(NumberText.of(weight.kilograms)) kg")
                        .font(Theme.mono(14))
                }
                .paperRow()
            }
            .onDelete { offsets in
                for index in offsets { modelContext.delete(listedWeights[index]) }
            }
        } header: {
            SectionLabel(title: "Body weight").listHeaderInsets()
        }
    }

    private var todaysFoods: [FoodEntry] {
        foods.filter { calendar.isDate($0.date, inSameDayAs: day) }
    }

    private var totals: DayTotals {
        DayTotals(todaysFoods.map(\.line), on: day, calendar: calendar)
    }

    private var listedWeights: [BodyWeight] {
        Array(weights.prefix(Self.weightsListed))
    }

    private func step(by days: Int) {
        day = calendar.date(byAdding: .day, value: days, to: day) ?? day
    }
}

private struct FoodRow: View {
    let food: FoodEntry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(food.name)
                    .font(Theme.grotesk(16))
                Text(food.date, format: .dateTime.hour().minute())
                    .font(Theme.mono())
                    .foregroundStyle(Theme.quiet)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                if let grams = food.grams {
                    Text("\(NumberText.of(grams)) g")
                        .font(Theme.mono(14))
                }
                if let calories = food.calories {
                    Text("\(calories) kcal")
                        .font(Theme.mono(14))
                }
                if let protein = food.protein {
                    Text("\(NumberText.of(protein)) g protein")
                        .font(Theme.mono())
                        .foregroundStyle(Theme.quiet)
                }
            }
        }
        .contentShape(Rectangle())
    }
}
