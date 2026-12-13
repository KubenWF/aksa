import Foundation
import SwiftData

/// Everything Aksa knows as one CSV file, and back. Each row says what it is in its first column.
struct Backup {
    let context: ModelContext
    var defaults = UserDefaults.standard

    struct Restored: Equatable {
        var payments = 0
        var subscriptions = 0
        var trainings = 0
        var sessions = 0
        var foods = 0
        var weights = 0
        var notes = 0
        var todos = 0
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
        case parent, weight, reps, done, calories, protein
        case event, todo, grams
        case weekdays, doneDay, created, exercise

        /// The columns of the first backups, which every backup has.
        static let required: [Column] = [.type, .date, .amount, .name]
    }

    private enum RowType: String {
        case setting, category, rule, subscription, payment
        case training, plannedExercise, session, sessionExercise, sessionSet, food, bodyWeight
        case note, noteBlock
        case todoItem, todoTick
    }

    private typealias Row = [Column: String]

    /// Excel needs the mark to read the file as UTF-8.
    private static let byteOrderMark = "\u{FEFF}"
    private static let keywordSeparator = ";"
    private static let dateStyle = Date.ISO8601FormatStyle()

    // MARK: Export

    func export() throws -> String {
        let money = try settingRows() + categoryRows() + ruleRows() + subscriptionRows() + paymentRows()
        let rows = try money + trainingRows() + sessionRows() + dietRows() + noteRows() + todoRows()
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

    private func trainingRows() throws -> [Row] {
        try context.fetch(FetchDescriptor<Training>(sortBy: [SortDescriptor(\.sortOrder)])).flatMap { training in
            let exercises: [Row] = training.orderedExercises.map { exercise in
                [
                    .type: RowType.plannedExercise.rawValue,
                    .parent: training.name,
                    .name: exercise.name,
                    .weight: Self.text(exercise.weight),
                    .reps: Self.text(exercise.reps),
                    .comment: exercise.note,
                    .order: String(exercise.sortOrder),
                ]
            }
            let row: Row = [
                .type: RowType.training.rawValue, .name: training.name, .order: String(training.sortOrder),
            ]
            return [row] + exercises
        }
    }

    private func sessionRows() throws -> [Row] {
        try context.fetch(FetchDescriptor<TrainingSession>(sortBy: [SortDescriptor(\.date)])).flatMap { session in
            let date = session.date.formatted(Self.dateStyle)
            let exercises: [Row] = session.orderedExercises.flatMap { exercise in
                let row: Row = [
                    .type: RowType.sessionExercise.rawValue,
                    .date: date,
                    .parent: session.trainingName,
                    .name: exercise.name,
                    .weight: Self.text(exercise.weight),
                    .reps: Self.text(exercise.reps),
                    .comment: exercise.note,
                    .done: String(exercise.isDone),
                    .order: String(exercise.sortOrder),
                ]
                let sets: [Row] = exercise.orderedSets.map { set in
                    [
                        .type: RowType.sessionSet.rawValue,
                        .date: date,
                        .parent: session.trainingName,
                        .exercise: String(exercise.sortOrder),
                        .weight: Self.text(set.weight),
                        .reps: Self.text(set.reps),
                        .order: String(set.sortOrder),
                    ]
                }
                return [row] + sets
            }
            let row: Row = [
                .type: RowType.session.rawValue, .date: date, .name: session.trainingName,
                .event: session.calendarEventID ?? "",
            ]
            return [row] + exercises
        }
    }

    private func dietRows() throws -> [Row] {
        let foods: [Row] = try context.fetch(FetchDescriptor<FoodEntry>(sortBy: [SortDescriptor(\.date)])).map { food in
            [
                .type: RowType.food.rawValue,
                .date: food.date.formatted(Self.dateStyle),
                .name: food.name,
                .calories: Self.text(food.calories),
                .grams: Self.text(food.grams),
                .protein: Self.text(food.protein),
            ]
        }
        let weights: [Row] = try context.fetch(FetchDescriptor<BodyWeight>(sortBy: [SortDescriptor(\.date)])).map { weight in
            [
                .type: RowType.bodyWeight.rawValue,
                .date: weight.date.formatted(Self.dateStyle),
                .weight: Self.text(weight.kilograms),
            ]
        }
        return foods + weights
    }

    private func noteRows() throws -> [Row] {
        try context.fetch(FetchDescriptor<EventNote>(sortBy: [SortDescriptor(\.date)])).flatMap { note in
            let date = note.date.formatted(Self.dateStyle)
            let blocks: [Row] = note.orderedBlocks.map { block in
                [
                    .type: RowType.noteBlock.rawValue,
                    .date: date,
                    .event: note.eventID,
                    .comment: block.text,
                    .todo: String(block.isTodo),
                    .done: String(block.isDone),
                    .order: String(block.sortOrder),
                ]
            }
            let row: Row = [.type: RowType.note.rawValue, .date: date, .name: note.title, .event: note.eventID]
            return [row] + blocks
        }
    }

    private func todoRows() throws -> [Row] {
        try context.fetch(FetchDescriptor<TodoItem>(sortBy: [SortDescriptor(\.created)])).flatMap { item in
            let created = item.created.formatted(Self.dateStyle)
            let ticks: [Row] = item.ticks.sorted { $0.day < $1.day }.map { tick in
                [
                    .type: RowType.todoTick.rawValue, .date: tick.day.formatted(Self.dateStyle),
                    .parent: item.text, .created: created,
                ]
            }
            let row: Row = [
                .type: RowType.todoItem.rawValue,
                .date: item.day.formatted(Self.dateStyle),
                .name: item.text,
                .weekdays: item.weekdays.map(String.init).joined(separator: Self.keywordSeparator),
                .doneDay: item.doneDay?.formatted(Self.dateStyle) ?? "",
                .created: created,
            ]
            return [row] + ticks
        }
    }

    private static func text(_ number: Decimal?) -> String {
        number.map { "\($0)" } ?? ""
    }

    private static func text(_ number: Int?) -> String {
        number.map(String.init) ?? ""
    }

    // MARK: Restore

    /// Adds what the file has and Aksa does not. Settings and categories take the file's values;
    /// everything else already here stays as it is. A file that cannot be read in full changes
    /// nothing.
    func restore(_ text: String) throws -> Restored {
        let rows = try Self.rows(of: text)
        // Unsaved changes made before the restore must not be lost if it fails.
        try context.save()
        do {
            var restored = try apply(rows)
            try applyTrainings(rows, &restored)
            try applyDiet(rows, &restored)
            try applyNotes(rows, &restored)
            try applyTodos(rows, &restored)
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
              Column.required.allSatisfy({ header.contains($0.rawValue) })
        else { throw Failure.notABackup }

        return try table.enumerated().dropFirst().map { index, fields in
            guard fields.count == header.count else { throw Failure.unreadableRow(index + 1) }
            var row: Row = [:]
            for (title, field) in zip(header, fields) {
                if let column = Column(rawValue: title) { row[column] = field }
            }
            return (index + 1, row)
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
            case .setting, .category, .training, .plannedExercise, .session, .sessionExercise, .sessionSet, .food, .bodyWeight,
                 .note, .noteBlock, .todoItem, .todoTick:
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

    private func applyTrainings(_ rows: [(number: Int, row: Row)], _ restored: inout Restored) throws {
        let knownTrainings = Set(try context.fetch(FetchDescriptor<Training>()).map(\.name))
        let knownSessions = Set(try context.fetch(FetchDescriptor<TrainingSession>()).map {
            DatedName(date: $0.date, name: $0.trainingName)
        })
        // Only new ones take exercises; a nil stands for one that was already here.
        var trainings: [String: Training?] = [:]
        var sessions: [DatedName: TrainingSession?] = [:]
        var sessionExercises: [ExerciseKey: SessionExercise] = [:]

        for (number, row) in rows {
            let name = row[.name] ?? ""
            switch RowType(rawValue: row[.type] ?? "") {
            case .training:
                guard !name.isEmpty, let order = Int(row[.order] ?? "") else { throw Failure.unreadableRow(number) }
                guard !knownTrainings.contains(name) else {
                    trainings.updateValue(nil, forKey: name)
                    continue
                }
                let training = Training(name: name, sortOrder: order)
                context.insert(training)
                trainings.updateValue(training, forKey: name)
                restored.trainings += 1
            case .plannedExercise:
                guard let exercise = Self.exercise(row), let parent = trainings[row[.parent] ?? ""]
                else { throw Failure.unreadableRow(number) }
                guard let training = parent else { continue }
                let planned = PlannedExercise(
                    name: exercise.line.name, weight: exercise.line.weight, reps: exercise.line.reps,
                    note: exercise.line.note, sortOrder: exercise.order
                )
                context.insert(planned)
                planned.training = training
            case .session:
                guard let date = Self.date(row[.date]) else { throw Failure.unreadableRow(number) }
                let key = DatedName(date: date, name: name)
                guard !knownSessions.contains(key) else {
                    sessions.updateValue(nil, forKey: key)
                    continue
                }
                let session = TrainingSession(date: date, trainingName: name)
                session.calendarEventID = row[.event].flatMap { $0.isEmpty ? nil : $0 }
                context.insert(session)
                sessions.updateValue(session, forKey: key)
                restored.sessions += 1
            case .sessionExercise:
                guard let exercise = Self.exercise(row), let date = Self.date(row[.date]),
                      let isDone = Bool(row[.done] ?? ""),
                      let parent = sessions[DatedName(date: date, name: row[.parent] ?? "")]
                else { throw Failure.unreadableRow(number) }
                guard let session = parent else { continue }
                let done = SessionExercise(
                    name: exercise.line.name, weight: exercise.line.weight, reps: exercise.line.reps,
                    note: exercise.line.note, sortOrder: exercise.order, isDone: isDone
                )
                context.insert(done)
                done.session = session
                sessionExercises[ExerciseKey(session: DatedName(date: date, name: row[.parent] ?? ""), order: exercise.order)] = done
            case .sessionSet:
                let key = DatedName(date: Self.date(row[.date]) ?? .distantPast, name: row[.parent] ?? "")
                guard let parent = sessions[key], let exerciseOrder = Int(row[.exercise] ?? ""),
                      let order = Int(row[.order] ?? "")
                else { throw Failure.unreadableRow(number) }
                guard parent != nil, let exercise = sessionExercises[ExerciseKey(session: key, order: exerciseOrder)] else { continue }
                let set = SessionSet(weight: Self.decimal(row[.weight]), reps: Int(row[.reps] ?? ""), sortOrder: order)
                context.insert(set)
                set.exercise = exercise
            default:
                break
            }
        }
    }

    private func applyDiet(_ rows: [(number: Int, row: Row)], _ restored: inout Restored) throws {
        let knownFoods = Set(try context.fetch(FetchDescriptor<FoodEntry>()).map { DatedName(date: $0.date, name: $0.name) })
        let knownWeights = Set(try context.fetch(FetchDescriptor<BodyWeight>()).map { DatedName(date: $0.date, name: "") })

        for (number, row) in rows {
            switch RowType(rawValue: row[.type] ?? "") {
            case .food:
                guard let date = Self.date(row[.date]), let name = row[.name], !name.isEmpty
                else { throw Failure.unreadableRow(number) }
                guard !knownFoods.contains(DatedName(date: date, name: name)) else { continue }
                let food = FoodEntry(
                    date: date, name: name, calories: Int(row[.calories] ?? ""), protein: Self.decimal(row[.protein])
                )
                food.grams = Self.decimal(row[.grams])
                context.insert(food)
                restored.foods += 1
            case .bodyWeight:
                guard let date = Self.date(row[.date]), let kilograms = Self.decimal(row[.weight])
                else { throw Failure.unreadableRow(number) }
                guard !knownWeights.contains(DatedName(date: date, name: "")) else { continue }
                context.insert(BodyWeight(date: date, kilograms: kilograms))
                restored.weights += 1
            default:
                break
            }
        }
    }

    private func applyNotes(_ rows: [(number: Int, row: Row)], _ restored: inout Restored) throws {
        let knownNotes = Set(try context.fetch(FetchDescriptor<EventNote>()).map(\.eventID))
        // Only new notes take lines; a nil stands for one that was already here.
        var notes: [String: EventNote?] = [:]

        for (number, row) in rows {
            let eventID = row[.event] ?? ""
            switch RowType(rawValue: row[.type] ?? "") {
            case .note:
                guard !eventID.isEmpty, let date = Self.date(row[.date]) else { throw Failure.unreadableRow(number) }
                guard !knownNotes.contains(eventID) else {
                    notes.updateValue(nil, forKey: eventID)
                    continue
                }
                let note = EventNote(eventID: eventID, title: row[.name] ?? "", date: date)
                context.insert(note)
                notes.updateValue(note, forKey: eventID)
                restored.notes += 1
            case .noteBlock:
                guard let isTodo = Bool(row[.todo] ?? ""), let isDone = Bool(row[.done] ?? ""),
                      let order = Int(row[.order] ?? ""), let parent = notes[eventID]
                else { throw Failure.unreadableRow(number) }
                guard let note = parent else { continue }
                let block = NoteBlock(text: row[.comment] ?? "", isTodo: isTodo, isDone: isDone, sortOrder: order)
                context.insert(block)
                block.note = note
            default:
                break
            }
        }
    }

    private func applyTodos(_ rows: [(number: Int, row: Row)], _ restored: inout Restored) throws {
        let knownTodos = Set(try context.fetch(FetchDescriptor<TodoItem>()).map { DatedName(date: $0.created, name: $0.text) })
        // Only new to-dos take ticks; a nil stands for one that was already here.
        var todos: [DatedName: TodoItem?] = [:]

        for (number, row) in rows {
            switch RowType(rawValue: row[.type] ?? "") {
            case .todoItem:
                let text = row[.name] ?? ""
                let weekdays = (row[.weekdays] ?? "").components(separatedBy: Self.keywordSeparator).filter { !$0.isEmpty }
                let numbers = weekdays.compactMap { Int($0) }.filter { (1 ... 7).contains($0) }
                guard !text.isEmpty, let day = Self.date(row[.date]), let created = Self.date(row[.created]),
                      numbers.count == weekdays.count
                else { throw Failure.unreadableRow(number) }
                let key = DatedName(date: created, name: text)
                guard !knownTodos.contains(key) else {
                    todos.updateValue(nil, forKey: key)
                    continue
                }
                let item = TodoItem(text: text, day: day, weekdays: numbers, created: created)
                item.doneDay = Self.date(row[.doneDay])
                context.insert(item)
                todos.updateValue(item, forKey: key)
                restored.todos += 1
            case .todoTick:
                guard let day = Self.date(row[.date]), let created = Self.date(row[.created]),
                      let parent = todos[DatedName(date: created, name: row[.parent] ?? "")]
                else { throw Failure.unreadableRow(number) }
                guard let item = parent else { continue }
                let tick = TodoTick(day: day)
                context.insert(tick)
                tick.item = item
            default:
                break
            }
        }
    }

    private static func exercise(_ row: Row) -> (line: ExerciseLine, order: Int)? {
        guard let name = row[.name], !name.isEmpty, let order = Int(row[.order] ?? "") else { return nil }
        let line = ExerciseLine(
            name: name, weight: decimal(row[.weight]), reps: Int(row[.reps] ?? ""), note: row[.comment] ?? ""
        )
        return (line, order)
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

    /// What makes two sessions, foods or weights the same one.
    private struct DatedName: Hashable {
        let second: Int
        let name: String

        init(date: Date, name: String) {
            second = Int(date.timeIntervalSince1970.rounded(.down))
            self.name = name
        }
    }

    /// An exercise of a session being restored.
    private struct ExerciseKey: Hashable {
        let session: DatedName
        let order: Int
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
