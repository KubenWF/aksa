import Testing
@testable import Aksa

struct CategorizerTests {
    static let keywords: [(category: String, words: [String])] = [
        (category: "Groceries", words: ["lidl", "zabka"]),
        (category: "Eating out", words: ["mcdonald", "bolt food", "bar"]),
        (category: "Transport", words: ["bolt", "bp"]),
    ]

    static func category(for merchant: String, rules: [String: String] = [:]) -> String? {
        Categorizer.category(for: merchant, rules: rules, keywords: keywords)
    }

    @Test(arguments: [
        ("LIDL 1432", "lidl"),
        ("Żabka Z5512", "zabka z5512"),
        ("McDonald's", "mcdonald s"),
        ("  Bolt.eu/o/2411  ", "bolt eu o"),
        ("1234", ""),
    ])
    func reducesAMerchantToItsKey(merchant: String, key: String) {
        #expect(Categorizer.key(for: merchant) == key)
    }

    @Test(arguments: [
        ("LIDL 1432", "Groceries"),
        ("Żabka Z5512", "Groceries"),
        ("McDonalds Warszawa", "Eating out"),
        ("BOLT.EU", "Transport"),
        ("Bolt Food", "Eating out"),
        ("BP Station 12", "Transport"),
        ("Sky Bar", "Eating out"),
    ])
    func findsTheCategoryByKeyword(merchant: String, expected: String) {
        #expect(Self.category(for: merchant) == expected)
    }

    @Test(arguments: ["Barber Shop", "BPay", "Corner Shop", "", "0042"])
    func leavesAnUnknownMerchantUncategorized(merchant: String) {
        #expect(Self.category(for: merchant) == nil)
    }

    @Test func aLearnedRuleBeatsAKeyword() {
        #expect(Self.category(for: "Lidl 0077", rules: ["lidl": "Other"]) == "Other")
    }
}
