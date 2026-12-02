import SwiftData
import SwiftUI

/// Adds a category, or changes one's name, look and monthly budget.
struct CategoryEditor: View {
    /// Nil adds a new category.
    let category: SpendingCategory?
    let nextSortOrder: Int

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var symbol: String
    @State private var colorName: String
    @State private var budgetText: String

    private static let symbols = [
        "cart", "fork.knife", "cup.and.saucer", "car", "bus", "airplane", "fuelpump", "bag",
        "tshirt", "cross.case", "pills", "dumbbell", "popcorn", "gamecontroller", "music.note",
        "book", "doc.text", "house", "bolt", "wifi", "phone", "gift", "pawprint", "graduationcap",
        "scissors", "wrench.and.screwdriver", "heart", "sparkles", "creditcard", "square.grid.2x2",
    ]
    private static let symbolColumns = [GridItem(.adaptive(minimum: 44))]
    private static let swatchSide: CGFloat = 30

    init(category: SpendingCategory?, nextSortOrder: Int) {
        self.category = category
        self.nextSortOrder = nextSortOrder
        _name = State(initialValue: category?.name ?? "")
        _symbol = State(initialValue: category?.symbol ?? Self.symbols[0])
        _colorName = State(initialValue: category?.colorName ?? CategoryColor.blue.rawValue)
        _budgetText = State(initialValue: category?.monthlyBudget.map { "\($0)" } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    LabeledContent("Monthly budget") {
                        TextField("None", text: $budgetText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Section {
                    HStack {
                        ForEach(CategoryColor.allCases, id: \.self) { choice in
                            Button {
                                colorName = choice.rawValue
                            } label: {
                                Rectangle()
                                    .fill(choice.color)
                                    .frame(width: Self.swatchSide, height: Self.swatchSide)
                                    .overlay {
                                        if choice.rawValue == colorName {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(Theme.ink)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(choice.rawValue)
                            .frame(maxWidth: .infinity)
                        }
                    }
                } header: {
                    SectionLabel(title: "Colour")
                }
                Section {
                    LazyVGrid(columns: Self.symbolColumns, spacing: 12) {
                        ForEach(Self.symbols, id: \.self) { choice in
                            Button {
                                symbol = choice
                            } label: {
                                Image(systemName: choice)
                                    .frame(width: 40, height: 40)
                                    .foregroundStyle(Theme.ink)
                                    .background(choice == symbol ? tint : Color.clear)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(choice)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    SectionLabel(title: "Symbol")
                }
            }
            .formOnPaper()
            .navigationTitle(category == nil ? "New category" : "Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(trimmedName.isEmpty)
                }
            }
        }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var tint: Color {
        CategoryColor(rawValue: colorName)?.color ?? Theme.mist
    }

    private func save() {
        let saved = category ?? SpendingCategory(name: "", symbol: symbol, colorName: colorName, sortOrder: nextSortOrder)
        if category == nil { modelContext.insert(saved) }
        saved.name = trimmedName
        saved.symbol = symbol
        saved.colorName = colorName
        saved.monthlyBudget = AmountParser.parse(budgetText)
        dismiss()
    }
}
