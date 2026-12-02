import SwiftUI

/// The colours a category can have, stored by name.
enum CategoryColor: String, CaseIterable {
    case red, orange, yellow, green, mint, blue, purple, pink, gray

    /// Light enough for the near-black symbol drawn on them.
    var color: Color {
        switch self {
        case .red: Color(hex: 0xF2786D)
        case .orange: Color(hex: 0xF7A978)
        case .yellow: Color(hex: 0xF4DA76)
        case .green: Color(hex: 0x62C993)
        case .mint: Color(hex: 0x8CD6CF)
        case .blue: Color(hex: 0x8DB9F2)
        case .purple: Color(hex: 0xBBA3F0)
        case .pink: Theme.pink
        case .gray: Theme.mist
        }
    }
}

/// A category's symbol on its colour; a question mark on paper for "Uncategorized".
struct CategoryBadge: View {
    let category: SpendingCategory?

    private static let uncategorizedSymbol = "questionmark"
    private static let side: CGFloat = 34

    var body: some View {
        Image(systemName: category?.symbol ?? Self.uncategorizedSymbol)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.ink)
            .frame(width: Self.side, height: Self.side)
            .background(category?.tint ?? Theme.paper)
            .border(Theme.ink, width: category == nil ? Theme.hairline : 0)
            .accessibilityHidden(true)
    }
}

extension SpendingCategory {
    var tint: Color { CategoryColor(rawValue: colorName)?.color ?? Theme.mist }
}

extension Optional where Wrapped == SpendingCategory {
    var displayName: String { self?.name ?? "Uncategorized" }
}
