import Foundation

/// Decides a merchant's category from what the user taught and from keywords. Knows nothing of the
/// database: categories are whatever `ID` the caller uses.
enum Categorizer {
    /// The merchant reduced to what identifies it: lowercase, no accents or punctuation, and no
    /// bare numbers, so "LIDL 1432" and "Lidl 0077" are one merchant.
    static func key(for merchant: String) -> String {
        merchant
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .filter { !$0.allSatisfy(\.isNumber) }
            .joined(separator: " ")
    }

    /// Keywords this short must be a whole word of the merchant's name ("bp", "bar"); longer ones
    /// may start one ("mcdonald" in "McDonalds").
    private static let wholeWordLength = 3

    /// A learned rule for this merchant wins. Otherwise the category owning the longest keyword
    /// found in the merchant's name, so "bolt food" beats "bolt".
    static func category<ID>(
        for merchant: String,
        rules: [String: ID],
        keywords: [(category: ID, words: [String])]
    ) -> ID? {
        let merchantKey = key(for: merchant)
        guard !merchantKey.isEmpty else { return nil }
        if let learned = rules[merchantKey] { return learned }

        let padded = " " + merchantKey + " "
        var best: (category: ID, length: Int)?
        for entry in keywords {
            for word in entry.words where word.count > (best?.length ?? 0) && found(word, in: padded) {
                best = (entry.category, word.count)
            }
        }
        return best?.category
    }

    private static func found(_ keyword: String, in paddedKey: String) -> Bool {
        let needle = keyword.count <= wholeWordLength ? " \(keyword) " : " \(keyword)"
        return paddedKey.contains(needle)
    }
}
