import Foundation
import SwiftData

/// Everything Aksa knows as one CSV file, and back. Each row says what it is in its first column.
struct Backup {
    let context: ModelContext
    var defaults = UserDefaults.standard

    struct Restored: Equatable {
        var payments = 0
        var subscriptions = 0
    }

    enum Failure: LocalizedError, Equatable {
        case notABackup
        case unreadableRow(Int)

        var errorDescription: String? {
            switch self {
            case .notABackup: "This file is not an Aksa backup."
            case .unreadableRow(let row): "Row \(row) of the file could not be read. Nothing was changed."
            }
        }
    }

    private enum Column: String, CaseIterable {
        case type, date, amount, name, category, comment, card, source, cycle, anchor, active
        case symbol, colour, keywords, order, needsReview, rawAmount
    }

    private enum RowType: String {
        case setting, category, rule, subscription, payment
    }

    private typealias Row = [Column: String]

    /// Excel needs the mark to read the file as UTF-8.
    private static let byteOrderMark = "\u{FEFF}"
    private static let keywordSeparator = ";"
    private static let dateStyle = Date.ISO8601FormatStyle()

    // MARK: Export

    func export() throws -> String {
        let rows = try settingRows() + categoryRows() + ruleRows() + subscriptionRows() + paymentRows()
        let table = [Column.allCases.map(\.rawValue)] + rows.map { row in
            Column.allCases.map { row[$0] ?? "" }
        }
        return Self.byteOrderMark + CSV.encode(table)
    }

    private func settingRows() -> [Row] {
        [Preferences.currencyKey, Preferences.budgetKey].compactMap { key in
            defaults.string(forKey: key).map { [.type: RowType.setting.rawValue, .name: key, .comment: $0] }
        }
    }

    private func categoryRows() throws -> [Row] {
        try context.fetch(FetchDescriptor<SpendingCategory>(sortBy: [SortDescriptor(\.sortOrder)])).map { category in
            [
                .type: RowType.category.rawValue,
                .name: category.name,
                .amount: category.monthlyBudget.map { "\($0)" } ?? "",
                .symbol: category.symbol,
                .colour: category.colorName,
                .keywords: category.keywords.joined(separator: Self.keywordSeparator),
                .order: String(category.sortOrder),
            ]
        }
    }

    private func ruleRows() throws -> [Row] {
        try context.fetch(FetchDescriptor<MerchantRule>()).compactMap { rule in
            guard let category = rule.category else { return nil }
            return [.type: RowType.rule.rawValue, .name: rule.merchantKey, .category: category.name]
        }
    }

    private func subscriptionRows() throws -> [Row] {
        try context.fetch(FetchDescriptor<Subscription>()).map { subscription in
            [
                .type: RowType.subscription.rawValue,
                .name: subscription.name,
                .date: subscription.nextPayment.formatted(Self.dateStyle),
                .anchor: subscription.anchor.formatted(Self.dateStyle),
                .amount: "\(subscription.price)",
                .cycle: subscription.cycle.rawValue,
                .active: String(subscription.isActive),
                .category: subscription.category?.name ?? "",
            ]
        }
    }

    private func paymentRows() throws -> [Row] {
        try context.fetch(FetchDescriptor<Payment>(sortBy: [SortDescriptor(\.date)])).map { payment in
            [
                .type: RowType.payment.rawValue,
                .date: payment.date.formatted(Self.dateStyle),
                .amount: "\(payment.amount)",
                .name: payment.merchant,
                .category: payment.category?.name ?? "",
                .comment: payment.note,
                .card: payment.cardName,
                .source: payment.source.rawValue,
                .needsReview: String(payment.needsReview),
                .rawAmount: payment.rawAmount,
            ]
        }
    }

    // MARK: Restore

    /// Adds what the file has and Aksa does not. Settings and categories take the file's values;
    /// payments, subscriptions and learned merchants already here stay as they are. A file that
    /// cannot be read in full changes nothing.
    func restore(_ text: String) throws -> Restored {
        let rows = try Self.rows(of: text)
        // Unsaved changes made before the restore must not be lost if it fails.
        try context.save()
        do {
            let restored = try apply(rows)
            try context.save()
            applySettings(rows)
            return restored
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func rows(of text: String) throws -> [(number: Int, row: Row)] {
        guard let table = CSV.decode(text), let header = table.first,
              header == Column.allCases.map(\.rawValue)
        else { throw Failure.notABackup }

        return try table.enumerated().dropFirst().map { index, fields in
            guard fields.count == header.count else { throw Failure.unreadableRow(index + 1) }
            return (index + 1, Row(uniqueKeysWithValues: zip(Column.allCases, fields)))
        }
    }

    private func apply(_ rows: [(number: Int, row: Row)]) throws -> Restored {
        var restored = Restored()
        var categories: [String: SpendingCategory] = [:]
        for category in try context.fetch(FetchDescriptor<SpendingCategory>()) {
            categories[category.name] = category
        }
        var knownRules = Set(try context.fetch(FetchDescriptor<MerchantRule>()).map(\.merchantKey))
        let knownSubscriptions = Set(try context.fetch(FetchDescriptor<Subscription>()).map(\.name))
        let knownPayments = Set(try context.fetch(FetchDescriptor<Payment>()).map(PaymentKey.init))

        // Categories first, since the other rows name them.
        for (number, row) in rows where row[.type] == RowType.category.rawValue {
            let name = row[.name] ?? ""
            guard !name.isEmpty, let order = Int(row[.order] ?? "") else { throw Failure.unreadableRow(number) }
            let category = categories[name] ?? SpendingCategory(name: name, symbol: "", colorName: "", sortOrder: order)
            if categories[name] == nil {
                context.insert(category)
                categories[name] = category
            }
            category.symbol = row[.symbol] ?? ""
            category.colorName = row[.colour] ?? ""
            category.sortOrder = order
            category.keywords = (row[.keywords] ?? "").components(separatedBy: Self.keywordSeparator).filter { !$0.isEmpty }
            category.monthlyBudget = Self.decimal(row[.amount])
        }

        for (number, row) in rows {
            guard let type = RowType(rawValue: row[.type] ?? "") else { throw Failure.unreadableRow(number) }
            let category = categories[row[.category] ?? ""]
            switch type {
            case .setting, .category:
                break
            case .rule:
                let key = row[.name] ?? ""
                guard let category, !key.isEmpty else { throw Failure.unreadableRow(number) }
                if knownRules.insert(key).inserted {
                    context.insert(MerchantRule(merchantKey: key, category: category))
                }
            case .subscription:
                guard let subscription = Self.subscription(row) else { throw Failure.unreadableRow(number) }
                guard !knownSubscriptions.contains(subscription.name) else { continue }
                context.insert(subscription)
                subscription.category = category
                restored.subscriptions += 1
            case .payment:
                guard let payment = Self.payment(row) else { throw Failure.unreadableRow(number) }
                guard !knownPayments.contains(PaymentKey(payment)) else { continue }
                context.insert(payment)
                payment.category = category
                restored.payments += 1
            }
        }
        return restored
    }

    private func applySettings(_ rows: [(number: Int, row: Row)]) {
        for (_, row) in rows where row[.type] == RowType.setting.rawValue {
            guard let key = row[.name], [Preferences.currencyKey, Preferences.budgetKey].contains(key) else { continue }
            defaults.set(row[.comment] ?? "", forKey: key)
        }
    }

    private static func subscription(_ row: Row) -> Subscription? {
        guard let name = row[.name], !name.isEmpty,
              let price = decimal(row[.amount]),
              let cycle = BillingCycle(rawValue: row[.cycle] ?? ""),
              let anchor = date(row[.anchor]),
              let nextPayment = date(row[.date]),
              let isActive = Bool(row[.active] ?? "")
        else { return nil }
        let subscription = Subscription(name: name, price: price, cycle: cycle, firstPayment: anchor)
        subscription.nextPayment = nextPayment
        subscription.isActive = isActive
        return subscription
    }

    private static func payment(_ row: Row) -> Payment? {
        guard let date = date(row[.date]),
              let amount = decimal(row[.amount]),
              let source = Payment.Source(rawValue: row[.source] ?? ""),
              let needsReview = Bool(row[.needsReview] ?? "")
        else { return nil }
        return Payment(
            date: date,
            amount: amount,
            merchant: row[.name] ?? "",
            cardName: row[.card] ?? "",
            source: source,
            note: row[.comment] ?? "",
            needsReview: needsReview,
            rawAmount: row[.rawAmount] ?? ""
        )
    }

    private static func date(_ text: String?) -> Date? {
        try? dateStyle.parse(text ?? "")
    }

    /// Strict, unlike `AmountParser`: the file is Aksa's own, always with a point.
    private static func decimal(_ text: String?) -> Decimal? {
        guard let text, text.wholeMatch(of: /-?[0-9]+(\.[0-9]+)?/) != nil else { return nil }
        return Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// What makes two payments the same one. The file keeps whole seconds.
    private struct PaymentKey: Hashable {
        let second: Int
        let amount: Decimal
        let merchant: String

        init(_ payment: Payment) {
            second = Int(payment.date.timeIntervalSince1970.rounded(.down))
            amount = payment.amount
            merchant = payment.merchant
        }
    }
}
