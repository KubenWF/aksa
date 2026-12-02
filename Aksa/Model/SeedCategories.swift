/// The categories a new install starts with, each with the merchant words that point to it.
/// Keywords are written as `Categorizer.key(for:)` would reduce them: lowercase, no accents.
enum SeedCategories {
    struct Seed {
        let name: String
        let symbol: String
        let colorName: String
        let keywords: [String]
    }

    static let subscriptionsName = "Subscriptions"

    static let all: [Seed] = [
        Seed(name: "Groceries", symbol: "cart", colorName: "green", keywords: [
            "lidl", "aldi", "biedronka", "zabka", "carrefour", "auchan", "kaufland", "tesco", "spar",
            "rewe", "edeka", "netto", "penny", "dino", "stokrotka", "lewiatan", "intermarche",
            "billa", "coop", "migros", "walmart", "costco", "whole foods", "trader joe",
            "supermarket", "market", "grocery", "piekarnia", "bakery",
        ]),
        Seed(name: "Eating out", symbol: "fork.knife", colorName: "orange", keywords: [
            "mcdonald", "kfc", "burger king", "subway", "starbucks", "costa", "pizza", "sushi",
            "kebab", "restaurant", "restauracja", "cafe", "coffee", "kawiarnia", "bistro", "bar",
            "pub", "grill", "ramen", "bolt food", "uber eats", "wolt", "glovo", "pyszne", "deliveroo",
            "doordash",
        ]),
        Seed(name: "Transport", symbol: "car", colorName: "blue", keywords: [
            "bolt", "uber", "freenow", "free now", "lyft", "taxi", "orlen", "shell", "bp", "circle k",
            "lotos", "moya", "pkp", "intercity", "koleje", "ztm", "mpk", "jakdojade",
            "ryanair", "wizz", "lufthansa", "flixbus", "parking",
        ]),
        Seed(name: "Shopping", symbol: "bag", colorName: "pink", keywords: [
            "amazon", "allegro", "zalando", "ikea", "h m", "zara", "reserved", "decathlon",
            "media expert", "media markt", "rtv euro", "x kom", "apple store", "empik", "pepco",
            "tk maxx", "uniqlo", "nike", "adidas", "thomann", "aliexpress", "temu",
        ]),
        Seed(name: "Health", symbol: "cross.case", colorName: "red", keywords: [
            "apteka", "pharmacy", "rossmann", "hebe", "dm", "super pharm", "medicover", "luxmed",
            "lux med", "enel med", "dentist", "dental", "stomatolog", "clinic", "klinika", "optyk",
            "gym", "fitness", "booksy", "barber", "fryzjer",
        ]),
        Seed(name: "Entertainment", symbol: "popcorn", colorName: "purple", keywords: [
            "cinema", "kino", "multikino", "helios", "theatre", "teatr", "museum", "muzeum",
            "concert", "ticketmaster", "eventim", "steam", "playstation", "nintendo", "xbox",
            "bowling",
        ]),
        Seed(name: "Bills", symbol: "doc.text", colorName: "gray", keywords: [
            "orange", "t mobile", "vodafone", "upc", "vectra", "netia", "tauron",
            "pge", "enea", "energa", "pgnig", "insurance", "pzu", "rent", "czynsz",
        ]),
        Seed(name: subscriptionsName, symbol: "arrow.triangle.2.circlepath", colorName: "yellow", keywords: [
            "spotify", "netflix", "youtube", "icloud", "apple com bill", "hbo", "disney", "claude",
            "anthropic", "openai", "chatgpt", "adobe", "patreon",
        ]),
        Seed(name: "Other", symbol: "square.grid.2x2", colorName: "mint", keywords: []),
    ]

    static func make() -> [SpendingCategory] {
        all.enumerated().map { index, seed in make(seed, sortOrder: index) }
    }

    static func make(_ seed: Seed, sortOrder: Int) -> SpendingCategory {
        SpendingCategory(
            name: seed.name,
            symbol: seed.symbol,
            colorName: seed.colorName,
            sortOrder: sortOrder,
            keywords: seed.keywords
        )
    }
}
