import Foundation
import Testing
@testable import Aksa

/// The food list that comes with Aksa, and the numbers worked out from grams.
struct FoodCatalogTests {
    /// The list in the app, read from the app's own files.
    static let catalog: FoodCatalog = {
        let url = Bundle(for: BundleMarker.self).url(forResource: "foods", withExtension: "txt")
            ?? Bundle.main.url(forResource: "foods", withExtension: "txt")
        return url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(FoodCatalog.parse) ?? FoodCatalog(foods: [])
    }()

    private final class BundleMarker {}

    @Test func comesWithTheAppAndEveryFoodIsComplete() {
        #expect(Self.catalog.foods.count > 250)
        for food in Self.catalog.foods {
            #expect(!food.english.isEmpty && !food.russian.isEmpty && !food.ukrainian.isEmpty, "\(food.english)")
            #expect((0 ... 900).contains(food.per100.calories), "\(food.english)")
            #expect((0 ... 100).contains(food.per100.protein ?? -1), "\(food.english)")
        }
    }

    @Test func noMainNameIsUsedTwice() {
        for language in [\CatalogFood.english, \CatalogFood.russian, \CatalogFood.ukrainian] {
            let keys = Self.catalog.foods.map { NameKey.of($0[keyPath: language]) }
            #expect(Set(keys).count == keys.count)
        }
    }

    @Test(arguments: [("chicken", "Chicken breast, cooked"), ("курица", "Куриная грудка, готовая"), ("куряча", "Куряча грудка, готова")])
    func findsAFoodByAnyLanguage(typed: String, first: String) {
        #expect(Self.catalog.matching(typed, limit: 5).first?.name == first)
    }

    @Test func findsAFoodByAnotherOfItsNames() {
        let first = Self.catalog.matching("курка", limit: 5).first
        #expect(first?.per100 == Nutrition(calories: 165, protein: 31))
    }

    @Test func putsNamesStartingWithTheTextFirst() {
        let names = Self.catalog.matching("rice", limit: 10).map(\.name)
        #expect(names.first?.hasPrefix("Rice") == true)
        #expect(names.contains("Fried rice with chicken"))
        #expect(names.firstIndex(of: "Fried rice with chicken")! > names.firstIndex { $0.hasPrefix("Rice") }!)
    }

    @Test func readsLinesAndSkipsWhatItCannot() {
        let catalog = FoodCatalog.parse("""
        # comment
        Oats|Овсянка|Вівсянка|379|13.2|porridge; oatmeal
        broken line
        Tea|Чай|Чай|x|0|
        """)
        #expect(catalog.foods.count == 1)
        #expect(catalog.foods[0].otherNames == ["porridge", "oatmeal"])
        #expect(catalog.food(named: " OATMEAL ")?.english == "Oats")
        #expect(catalog.matching("", limit: 5).isEmpty)
    }

    @Test func scalesToTheGrams() {
        let chicken = Nutrition(calories: 165, protein: 31)
        let portion = chicken.scaled(toGrams: 150)
        #expect(portion.calories == 248)
        #expect(portion.protein == Decimal(string: "46.5"))
        #expect(Nutrition(calories: 379, protein: Decimal(string: "13.2")).scaled(toGrams: 45).protein == Decimal(string: "5.9"))
    }

    @Test func yourOwnEntryBeatsTheList() throws {
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        var older = FoodLine(date: date, name: "Oats", calories: 200, protein: nil)
        older.grams = 50
        var latest = FoodLine(date: date.addingTimeInterval(60), name: "oats", calories: 300, protein: 12)
        latest.grams = 80
        let per100 = try #require(FoodNutrition.per100(of: "Oats", eaten: [older, latest], catalog: Self.catalog))
        #expect(per100.calories == 375)
        #expect(per100.protein == 15)
    }

    @Test func fallsBackToTheListAndThenToNothing() {
        let noGrams = FoodLine(date: .now, name: "Banana", calories: 120, protein: nil)
        #expect(FoodNutrition.per100(of: "banana", eaten: [noGrams], catalog: Self.catalog)?.calories == 89)
        #expect(FoodNutrition.per100(of: "Grandma's pie", eaten: [], catalog: Self.catalog) == nil)
    }
}
