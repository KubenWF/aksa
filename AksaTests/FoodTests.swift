import Foundation
import Testing
@testable import Aksa

struct FoodTests {
    static let calendar: Calendar = {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        return utc
    }()

    static func food(_ name: String, _ calories: Int? = nil, _ protein: Decimal? = nil, day: Int, hour: Int = 12) -> FoodLine {
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
        return FoodLine(date: date, name: name, calories: calories, protein: protein)
    }

    @Test func totalsOneDayAndToleratesMissingNumbers() {
        let foods = [
            Self.food("Oats", 350, 12.5, day: 2, hour: 0), Self.food("Coffee", day: 2), Self.food("Eggs", nil, 18, day: 2, hour: 23),
            Self.food("Pizza", 900, 30, day: 3, hour: 0),
        ]
        let totals = DayTotals(foods, on: foods[1].date, calendar: Self.calendar)
        #expect(totals.calories == 350)
        #expect(totals.protein == 30.5)
    }

    @Test func totalsTheGramsToo() {
        var oats = Self.food("Oats", day: 2)
        oats.grams = 80
        var chicken = Self.food("Chicken", 300, 45, day: 2)
        chicken.grams = 200
        let totals = DayTotals([oats, chicken], on: oats.date, calendar: Self.calendar)
        #expect(totals.grams == 280)
        #expect(!totals.isEmpty)
        #expect(totals.summary == "300 kcal · 45 g protein · 280 g")
    }

    @Test func showsOnlyTheAmountsKnown() {
        var oats = Self.food("Oats", day: 2)
        oats.grams = 80
        #expect(oats.amounts == "80 g")
        #expect(Self.food("Coffee", day: 2).amounts.isEmpty)
        #expect(DayTotals([Self.food("Coffee", day: 2)], on: oats.date, calendar: Self.calendar).isEmpty)
    }

    @Test func suggestsMostEatenFirstWithTheLatestNumbers() {
        let foods = [
            Self.food("Oats", 300, 10, day: 1), Self.food("oats ", 350, 12, day: 3), Self.food("Eggs", 200, 18, day: 4),
        ]
        let suggested = FoodSuggestions.matching("", in: foods, limit: 5)
        #expect(suggested.map(\.name) == ["oats ", "Eggs"])
        #expect(suggested[0].calories == 350)
    }

    @Test func suggestsOnlyWhatMatchesUpToTheLimit() {
        let foods = [Self.food("Chicken rice", day: 1), Self.food("Żurek", day: 2), Self.food("Rice", day: 3)]
        #expect(FoodSuggestions.matching("RICE", in: foods, limit: 5).map(\.name) == ["Rice", "Chicken rice"])
        #expect(FoodSuggestions.matching("zurek", in: foods, limit: 5).map(\.name) == ["Żurek"])
        #expect(FoodSuggestions.matching("rice", in: foods, limit: 1).count == 1)
        #expect(FoodSuggestions.matching("soup", in: foods, limit: 5).isEmpty)
    }
}
