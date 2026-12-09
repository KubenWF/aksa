import SwiftData
import SwiftUI

/// Food's colour in the calendar, apart from the kinds of event.
let foodTint = Color(hex: 0x8CD6CF)

/// The foods of the day shown in Calendar, in the order eaten, after the way to add one, which
/// stays in sight however many there are; the day's totals below.
struct DayFoodRow: View {
    let day: Date
    let open: (FoodEntry) -> Void
    let add: () -> Void

    @Query(sort: \FoodEntry.date) private var foods: [FoodEntry]
    private let calendar = Calendar.current

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                GutterLabel(text: "food")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Button(action: add) {
                            Label("Food", systemImage: "plus")
                                .font(Theme.grotesk(13))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .border(Theme.ink, width: Theme.hairline)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add food")
                        ForEach(eaten) { food in
                            Button { open(food) } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 5) {
                                    Text(food.name)
                                        .font(Theme.grotesk(13))
                                    if let grams = food.grams {
                                        Text("\(NumberText.of(grams)) g")
                                            .font(Theme.mono(10))
                                    }
                                }
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(foodTint)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.trailing, Theme.margin)
                }
            }
            if !totals.isEmpty {
                Text(totals.summary)
                    .font(Theme.mono(10))
                    .foregroundStyle(Theme.quiet)
                    .padding(.leading, TimeGrid.gutter)
            }
        }
        .padding(.vertical, 8)
        .foregroundStyle(Theme.ink)
    }

    private var eaten: [FoodEntry] {
        foods.filter { calendar.isDate($0.date, inSameDayAs: day) }
    }

    private var totals: DayTotals {
        DayTotals(eaten.map(\.line), on: day, calendar: calendar)
    }
}

/// A small name in the grid's left margin.
struct GutterLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.mono(9))
            .foregroundStyle(Theme.quiet)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: TimeGrid.gutter - 6, alignment: .trailing)
            .padding(.trailing, 6)
    }
}
