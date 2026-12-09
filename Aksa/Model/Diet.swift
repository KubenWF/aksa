import Foundation
import SwiftData

/// Something eaten. Its weight, calories and protein are there only when the user knew them.
@Model
final class FoodEntry {
    var date: Date
    var name: String
    var calories: Int?
    /// In grams.
    var protein: Decimal?
    /// How much was eaten, in grams.
    var grams: Decimal? = nil

    init(date: Date, name: String, calories: Int?, protein: Decimal?) {
        self.date = date
        self.name = name
        self.calories = calories
        self.protein = protein
    }

    var line: FoodLine {
        FoodLine(date: date, name: name, calories: calories, protein: protein, grams: grams)
    }
}

@Model
final class BodyWeight {
    var date: Date
    var kilograms: Decimal

    init(date: Date, kilograms: Decimal) {
        self.date = date
        self.kilograms = kilograms
    }
}
