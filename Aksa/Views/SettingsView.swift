import SwiftData
import SwiftUI

/// The currency, the monthly budget, the categories with their budgets, the backup and the setup guide.
struct SettingsView: View {
    @AppStorage(Preferences.currencyKey) private var currencyCode = Preferences.defaultCurrency
    @AppStorage(Preferences.budgetKey) private var budgetText = ""
    @Query(sort: \SpendingCategory.sortOrder) private var categories: [SpendingCategory]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var edited: SpendingCategory?
    @State private var addingCategory = false
    @State private var editMode = EditMode.inactive

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScreenHeader(title: "Settings") {
                    HStack(spacing: 20) {
                        Button { editMode = isEditing ? .inactive : .active } label: {
                            Text(isEditing ? "Done" : "Edit").underlinedLink()
                        }
                        Button { dismiss() } label: {
                            Text("Close").underlinedLink()
                        }
                    }
                    .buttonStyle(.plain)
                }
                Form {
                    GoogleSection()

                    Section {
                        Picker("Currency", selection: $currencyCode) {
                            ForEach(Locale.commonISOCurrencyCodes, id: \.self) { code in
                                Text(Self.currencyName(code)).tag(code)
                            }
                        }
                        .pickerStyle(.navigationLink)
                        LabeledContent("Monthly budget") {
                            TextField("None", text: $budgetText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                        }
                    } footer: {
                        Footnote("The budget is for everything you spend in a month. Categories can have their own below.")
                    }

                    Section {
                        ForEach(categories) { category in
                            Button {
                                edited = category
                            } label: {
                                CategorySettingsRow(category: category)
                            }
                            .tint(.primary)
                        }
                        .onMove(perform: move)
                        .onDelete(perform: delete)
                        Button("Add category", systemImage: "plus") { addingCategory = true }
                    } header: {
                        SectionLabel(title: "Categories")
                    } footer: {
                        Footnote("Deleting a category leaves its payments uncategorized.")
                    }

                    BackupSection()

                    Section {
                        NavigationLink("How to log Apple Pay payments") { SetupGuideView() }
                    } header: {
                        SectionLabel(title: "Setup")
                    }
                }
                .formOnPaper()
                .scrollDismissesKeyboard(.immediately)
                .environment(\.editMode, $editMode)
            }
            .background(Theme.paper)
            .foregroundStyle(Theme.ink)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $edited) { category in
                CategoryEditor(category: category, nextSortOrder: nextSortOrder)
            }
            .sheet(isPresented: $addingCategory) {
                CategoryEditor(category: nil, nextSortOrder: nextSortOrder)
            }
        }
    }

    private var isEditing: Bool { editMode == .active }

    private var nextSortOrder: Int {
        (categories.map(\.sortOrder).max() ?? -1) + 1
    }

    private static func currencyName(_ code: String) -> String {
        guard let name = Locale.current.localizedString(forCurrencyCode: code) else { return code }
        return "\(code) · \(name)"
    }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = categories
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, category) in ordered.enumerated() {
            category.sortOrder = index
        }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(categories[index])
        }
    }
}

private struct CategorySettingsRow: View {
    let category: SpendingCategory

    var body: some View {
        HStack(spacing: 12) {
            CategoryBadge(category: category)
            Text(category.name)
                .font(Theme.grotesk(16))
            Spacer()
            if let budget = category.monthlyBudget {
                MoneyText(budget)
                    .font(Theme.mono(14))
                    .foregroundStyle(Theme.quiet)
            }
        }
        .contentShape(Rectangle())
    }
}

/// Who is signed in to Google, and the way in or out.
private struct GoogleSection: View {
    @Environment(GoogleAccount.self) private var google
    @State private var signingOut = false

    var body: some View {
        Section {
            if google.isSignedIn {
                LabeledContent("Signed in", value: google.email ?? "Google account")
                Button("Sign out", role: .destructive) {
                    signingOut = true
                    Task {
                        await google.signOut()
                        signingOut = false
                    }
                }
                .disabled(signingOut)
            } else {
                GoogleSignInButton()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Theme.paper)
            }
        } header: {
            SectionLabel(title: "Google")
        } footer: {
            Footnote("Aksa reads and adds events in your Google Calendar. The login stays on this phone.")
        }
    }
}
