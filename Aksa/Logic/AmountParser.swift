import Foundation

/// Reads the amount Shortcuts passes, which is text in the phone's regional format, with or without
/// a currency sign: "$12.34", "12,34 €", "1 234,50", "1,234.50", "₸ 4 500".
enum AmountParser {
    private static let decimalMarks: Set<Character> = [".", ","]
    private static let groupLength = 3

    /// The amount as a positive number, or nil when the text holds no digits.
    static func parse(_ text: String) -> Decimal? {
        let kept = text.filter { $0.isASCII && ($0.isNumber || decimalMarks.contains($0)) }
        let trimmed = kept.trimmingCharacters(in: CharacterSet(charactersIn: ".,"))
        guard !trimmed.isEmpty else { return nil }

        guard let markIndex = trimmed.lastIndex(where: decimalMarks.contains) else {
            return Decimal(string: trimmed)
        }
        let whole = trimmed[..<markIndex].filter(\.isNumber)
        let fraction = trimmed[trimmed.index(after: markIndex)...]
        if separatesThousands(mark: trimmed[markIndex], in: trimmed, digitsAfter: fraction.count) {
            return Decimal(string: whole + fraction)
        }
        return Decimal(string: "\(whole).\(fraction)")
    }

    /// "1,234" and "1.234.567" group thousands; "1,234.50" and "12,34" do not. A lone mark before
    /// exactly three digits is read as grouping, since no currency in use here has three decimals.
    private static func separatesThousands(mark: Character, in text: String, digitsAfter: Int) -> Bool {
        let otherMarkPresent = text.contains { decimalMarks.contains($0) && $0 != mark }
        return digitsAfter == groupLength && !otherMarkPresent
    }
}
