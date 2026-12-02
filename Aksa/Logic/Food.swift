import Foundation

/// Something eaten, as the sums and suggestions see it.
struct FoodLine: Equatable {
    let date: Date
    let name: String
    let calories: Int?
    let protein: Decimal?
}

/// Calories and protein of one day. Foods without numbers add nothing.
struct DayTotals: Equatable {
    let calories: Int
    let protein: Decimal

    init(_ foods: [FoodLine], on day: Date, calendar: Calendar) {
        let eaten = foods.filter { calendar.isDate($0.date, inSameDayAs: day) }
        calories = eaten.reduce(0) { $0 + ($1.calories ?? 0) }
        protein = eaten.reduce(0) { $0 + ($1.protein ?? 0) }
    }
}

enum FoodSuggestions {
    /// The foods entered before that contain `text`, each once with its latest numbers: the most
    /// often eaten first, then the most recent. An empty text gives the usual foods.
    static func matching(_ text: String, in foods: [FoodLine], limit: Int) -> [FoodLine] {
        let typed = NameKey.of(text)
        let byName = Dictionary(grouping: foods) { NameKey.of($0.name) }
        return byName
            .filter { key, _ in typed.isEmpty || key.contains(typed) }
            .compactMap { _, entries in
                entries.max { $0.date < $1.date }.map { (latest: $0, count: entries.count) }
            }
            .sorted { ($0.count, $0.latest.date) > ($1.count, $1.latest.date) }
            .prefix(limit)
            .map(\.latest)
    }
}
