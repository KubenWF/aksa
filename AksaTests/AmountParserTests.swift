import Foundation
import Testing
@testable import Aksa

struct AmountParserTests {
    @Test(arguments: [
        ("12.34", "12.34"),
        ("$12.34", "12.34"),
        ("12,34 €", "12.34"),
        ("1,234.50", "1234.5"),
        ("1.234,50", "1234.5"),
        ("1 234,50", "1234.5"),
        ("1\u{00A0}234,50 ₽", "1234.5"),
        ("₸ 4 500", "4500"),
        ("1,234", "1234"),
        ("1.234.567", "1234567"),
        ("45", "45"),
        ("0.5", "0.5"),
        ("-12.34", "12.34"),
        ("USD 7.", "7"),
    ])
    func reads(text: String, expected: String) {
        #expect(AmountParser.parse(text) == Decimal(string: expected))
    }

    @Test(arguments: ["", "free", "€", "..."])
    func findsNoAmount(text: String) {
        #expect(AmountParser.parse(text) == nil)
    }
}
