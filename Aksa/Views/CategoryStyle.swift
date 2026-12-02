import SwiftUI

/// The colours a category can have, stored by name.
enum CategoryColor: String, CaseIterable {
    case red, orange, yellow, green, mint, blue, purple, pink, gray

    var color: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .mint: .mint
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .gray: .gray
        }
    }
}

/// A category's symbol on its colour; a question mark on grey for "Uncategorized".
struct CategoryBadge: View {
    let category: SpendingCategory?

    private static let uncategorizedSymbol = "questionmark"
    private static let side: CGFloat = 34

    var body: some View {
        Image(systemName: category?.symbol ?? Self.uncategorizedSymbol)
            .font(.subheadline)
            .foregroundStyle(.white)
            .frame(width: Self.side, height: Self.side)
            .background(tint, in: Circle())
    }

    private var tint: Color {
        guard let category else { return Color(.systemGray3) }
        return CategoryColor(rawValue: category.colorName)?.color ?? .gray
    }
}

extension Optional where Wrapped == SpendingCategory {
    var displayName: String { self?.name ?? "Uncategorized" }
}
