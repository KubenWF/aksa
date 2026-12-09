import Foundation

/// Calories and protein in 100 g of a food.
struct Nutrition: Equatable, Sendable {
    let calories: Decimal
    let protein: Decimal?

    /// For `grams` of the food: whole calories, protein to a tenth of a gram.
    func scaled(toGrams grams: Decimal) -> (calories: Int, protein: Decimal?) {
        let factor = grams / 100
        let calories = NSDecimalNumber(decimal: calories * factor).rounding(accordingToBehavior: Self.whole).intValue
        let protein = protein.map { ($0 * factor).rounded(toPlaces: 1) }
        return (calories, protein)
    }

    private static let whole = NSDecimalNumberHandler(
        roundingMode: .plain, scale: 0, raiseOnExactness: false, raiseOnOverflow: false,
        raiseOnUnderflow: false, raiseOnDivideByZero: false
    )
}

/// One food of the list that comes with Aksa.
struct CatalogFood: Equatable, Sendable {
    let english: String
    let russian: String
    let ukrainian: String
    let otherNames: [String]
    let per100: Nutrition

    var names: [String] { [english, russian, ukrainian] + otherNames }
}

/// A food offered while typing, under the name that fits what was typed.
struct FoodMatch: Equatable, Sendable {
    let name: String
    let per100: Nutrition
}

/// The common foods that come with Aksa, with their calories and protein per 100 g, found by any
/// of their names in English, Russian or Ukrainian.
struct FoodCatalog: Sendable {
    let foods: [CatalogFood]

    /// The list in the app, read once.
    static let bundled: FoodCatalog = {
        guard let url = Bundle.main.url(forResource: "foods", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return FoodCatalog(foods: []) }
        return parse(text)
    }()

    /// Reads lines of "English|Russian|Ukrainian|kcal|protein|other;names". Lines starting with #
    /// and lines that cannot be read are left out.
    static func parse(_ text: String) -> FoodCatalog {
        let foods = text.split(whereSeparator: \.isNewline).compactMap { line -> CatalogFood? in
            guard !line.hasPrefix("#") else { return nil }
            let fields = line.split(separator: "|", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard fields.count == 6, let calories = Decimal(string: fields[3]), let protein = Decimal(string: fields[4])
            else { return nil }
            return CatalogFood(
                english: fields[0], russian: fields[1], ukrainian: fields[2],
                otherNames: fields[5].split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
                per100: Nutrition(calories: calories, protein: protein)
            )
        }
        return FoodCatalog(foods: foods)
    }

    /// The food with exactly this name in any language.
    func food(named name: String) -> CatalogFood? {
        let key = NameKey.of(name)
        guard !key.isEmpty else { return nil }
        return foods.first { $0.names.contains { NameKey.of($0) == key } }
    }

    /// The foods whose names hold the text: a name that is exactly it first, then one starting with
    /// it, then a word in a name starting with it, then the rest. Within each, the list's order,
    /// which puts the usual version of a food (cooked) before the others.
    func matching(_ text: String, limit: Int) -> [FoodMatch] {
        let typed = NameKey.of(text)
        guard !typed.isEmpty else { return [] }
        let ranked = foods.enumerated().compactMap { index, food -> (rank: Int, index: Int, match: FoodMatch)? in
            let ranks = food.names.compactMap { Self.rank(of: NameKey.of($0), for: typed) }
            guard let best = ranks.min() else { return nil }
            return (best, index, FoodMatch(name: Self.shownName(of: food, for: typed), per100: food.per100))
        }
        return ranked
            .sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }
            .prefix(limit)
            .map(\.match)
    }

    private static func rank(of name: String, for typed: String) -> Int? {
        if name == typed { return 0 }
        if name.hasPrefix(typed) { return 1 }
        if name.split(separator: " ").contains(where: { $0.hasPrefix(typed) }) { return 2 }
        return name.contains(typed) ? 3 : nil
    }

    /// The food's name in the language of what was typed: the one that holds the text, or, when
    /// only another name did, by its alphabet. Ukrainian is told from Russian only by і, ї, є or ґ.
    private static func shownName(of food: CatalogFood, for typed: String) -> String {
        if let holding = [food.english, food.russian, food.ukrainian].first(where: { NameKey.of($0).contains(typed) }) {
            return holding
        }
        if typed.contains(where: { "іїєґ".contains($0) }) { return food.ukrainian }
        if typed.unicodeScalars.contains(where: { (0x0400 ... 0x04FF).contains($0.value) }) { return food.russian }
        return food.english
    }
}

/// How much is in a food: from what the user entered for it before, else from the list.
enum FoodNutrition {
    /// Per 100 g. The user's latest entry of this food with grams and calories wins over the list.
    static func per100(of name: String, eaten: [FoodLine], catalog: FoodCatalog) -> Nutrition? {
        let key = NameKey.of(name)
        guard !key.isEmpty else { return nil }
        let ownEntry = eaten
            .filter { NameKey.of($0.name) == key && ($0.grams ?? 0) > 0 && $0.calories != nil }
            .max { $0.date < $1.date }
        if let ownEntry, let grams = ownEntry.grams, let calories = ownEntry.calories {
            return Nutrition(
                calories: Decimal(calories) * 100 / grams,
                protein: ownEntry.protein.map { $0 * 100 / grams } ?? catalog.food(named: name)?.per100.protein
            )
        }
        return catalog.food(named: name)?.per100
    }
}

extension Decimal {
    /// Rounded half up to `places` decimals.
    func rounded(places: Int16 = 0) -> Decimal {
        rounded(toPlaces: places)
    }

    fileprivate func rounded(toPlaces places: Int16) -> Decimal {
        let handler = NSDecimalNumberHandler(
            roundingMode: .plain, scale: places, raiseOnExactness: false, raiseOnOverflow: false,
            raiseOnUnderflow: false, raiseOnDivideByZero: false
        )
        return NSDecimalNumber(decimal: self).rounding(accordingToBehavior: handler).decimalValue
    }
}
