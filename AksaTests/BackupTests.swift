import Foundation
import SwiftData
import Testing
@testable import Aksa

struct CSVTests {
    @Test func comesBackAsItWas() {
        let rows = [["plain", "a,b", "say \"hi\""], ["two\nlines", "", "żółć €"], ["", "", ""]]
        #expect(CSV.decode(CSV.encode(rows)) == rows)
    }

    @Test(arguments: ["a,b\r\nc,d\r\n", "a,b\nc,d", "\u{FEFF}a,b\r\n\r\nc,d"])
    func readsEitherLineEnding(text: String) {
        #expect(CSV.decode(text) == [["a", "b"], ["c", "d"]])
    }

    @Test func refusesAnOpenQuote() {
        #expect(CSV.decode("a,\"b") == nil)
    }
}

@MainActor
struct BackupTests {
    let container: ModelContainer
    let context: ModelContext
    let defaults: UserDefaults
    let backup: Backup

    init() throws {
        (container, context) = try Self.database()
        defaults = Self.emptyDefaults()
        backup = Backup(context: context, defaults: defaults)
    }

    static func database() throws -> (ModelContainer, ModelContext) {
        let container = try ModelContainer(
            for: Payment.self, SpendingCategory.self, MerchantRule.self, Subscription.self,
            Training.self, TrainingSession.self, FoodEntry.self, BodyWeight.self, EventNote.self, TodoItem.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        try CategoryBook(context: container.mainContext).seedIfEmpty()
        return (container, container.mainContext)
    }

    static func emptyDefaults() -> UserDefaults {
        UserDefaults(suiteName: "BackupTests-\(UUID().uuidString)")!
    }

    func category(_ name: String, in context: ModelContext) throws -> SpendingCategory {
        try #require(try context.fetch(FetchDescriptor<SpendingCategory>()).first { $0.name == name })
    }

    /// One of everything, with the awkward characters.
    func fill() throws {
        defaults.set("PLN", forKey: Preferences.currencyKey)
        defaults.set("3000,50", forKey: Preferences.budgetKey)
        let groceries = try category("Groceries", in: context)
        groceries.monthlyBudget = 800.25
        let pets = SpendingCategory(name: "Pets, \"all\"", symbol: "pawprint", colorName: "mint", sortOrder: 20)
        context.insert(pets)
        context.insert(MerchantRule(merchantKey: "corner shop", category: pets))
        let payment = Payment(
            date: Date(timeIntervalSince1970: 1_790_000_000.75), amount: Decimal(string: "186.40")!,
            merchant: "Lidl", cardName: "Visa", source: .automatic, note: "milk,\nbread", rawAmount: "186,40 zł"
        )
        context.insert(payment)
        payment.category = groceries
        context.insert(Payment(amount: 0, merchant: "", source: .manual, needsReview: true))
        let music = Subscription(name: "Music", price: 30.99, cycle: .yearly, firstPayment: Date(timeIntervalSince1970: 1_780_000_000))
        context.insert(music)
        music.nextPayment = Date(timeIntervalSince1970: 1_811_536_000)
        music.isActive = false
        music.category = pets
        let training = Training(name: "Legs, heavy", sortOrder: 1)
        context.insert(training)
        for (index, name) in ["Squat", "Crunch"].enumerated() {
            let planned = PlannedExercise(name: name, weight: index == 0 ? 7.5 : nil, reps: 8, note: "12-15 + \"drop\"", sortOrder: index)
            context.insert(planned)
            planned.training = training
        }
        let session = try TrainingBook(context: context).start(training, now: Date(timeIntervalSince1970: 1_790_000_100.5))
        session.orderedExercises[0].isDone = true
        TrainingBook(context: context).addSet(SetLine(weight: 10, reps: 6), order: 1, to: session.orderedExercises[0])
        session.calendarEventID = "abc_20261209"
        context.insert(FoodEntry(date: Date(timeIntervalSince1970: 1_790_000_200), name: "Rice, chicken", calories: 600, protein: 45.5))
        let coffee = FoodEntry(date: Date(timeIntervalSince1970: 1_790_000_300), name: "Coffee", calories: nil, protein: nil)
        coffee.grams = Decimal(string: "250.5")
        context.insert(coffee)
        context.insert(BodyWeight(date: Date(timeIntervalSince1970: 1_790_000_400), kilograms: 82.4))
        try NoteBook(context: context).save([
            NoteLine(text: "Bring: shoes, \"towel\""),
            NoteLine(text: "Book the court", isTodo: true, isDone: true),
            NoteLine(text: "Call\nback", isTodo: true),
        ], eventID: "evt_20261209", title: "Squash, again", date: Date(timeIntervalSince1970: 1_790_000_500))
        let todos = TodoBook(context: context)
        let daily = try todos.add("Vitamins, \"D\"", on: Date(timeIntervalSince1970: 1_790_000_600), weekdays: [2, 4], now: Date(timeIntervalSince1970: 1_790_000_600))
        try todos.toggle(daily, on: Date(timeIntervalSince1970: 1_790_000_600))
        let once = try todos.add("Call the bank", on: Date(timeIntervalSince1970: 1_790_000_700), weekdays: [], now: Date(timeIntervalSince1970: 1_790_000_700))
        try todos.toggle(once, on: Date(timeIntervalSince1970: 1_790_000_700))
        try context.save()
    }

    @Test func restoresEverythingIntoANewInstall() throws {
        try fill()
        let text = try backup.export()
        let (newContainer, newContext) = try Self.database()
        let newDefaults = Self.emptyDefaults()
        let restored = try Backup(context: newContext, defaults: newDefaults).restore(text)

        #expect(restored == Backup.Restored(
            payments: 2, subscriptions: 1, trainings: 1, sessions: 1, foods: 2, weights: 1, notes: 1, todos: 2
        ))
        #expect(newDefaults.string(forKey: Preferences.budgetKey) == "3000,50")
        #expect(newDefaults.string(forKey: Preferences.currencyKey) == "PLN")
        #expect(try category("Groceries", in: newContext).monthlyBudget == Decimal(string: "800.25"))
        #expect(try category("Groceries", in: newContext).keywords == category("Groceries", in: context).keywords)
        #expect(try newContext.fetchCount(FetchDescriptor<SpendingCategory>()) == SeedCategories.all.count + 1)

        let payment = try #require(try newContext.fetch(FetchDescriptor<Payment>()).first { $0.merchant == "Lidl" })
        #expect(payment.amount == Decimal(string: "186.40"))
        #expect(payment.note == "milk,\nbread")
        #expect(payment.category?.name == "Groceries")
        #expect(payment.date == Date(timeIntervalSince1970: 1_790_000_000))

        let music = try #require(try newContext.fetch(FetchDescriptor<Subscription>()).first)
        #expect(music.cycle == .yearly && !music.isActive && music.price == Decimal(string: "30.99"))
        #expect(music.nextPayment == Date(timeIntervalSince1970: 1_811_536_000))
        #expect(music.category?.name == "Pets, \"all\"")
        #expect(try CategoryBook(context: newContext).category(for: "Corner Shop 4")?.name == "Pets, \"all\"")

        let training = try #require(try newContext.fetch(FetchDescriptor<Training>()).first)
        #expect(training.orderedExercises.map(\.name) == ["Squat", "Crunch"])
        #expect(training.orderedExercises.map(\.weight) == [Decimal(string: "7.5"), nil])
        #expect(training.orderedExercises[0].note == "12-15 + \"drop\"")
        let session = try #require(try newContext.fetch(FetchDescriptor<TrainingSession>()).first)
        #expect(session.trainingName == "Legs, heavy")
        #expect(session.calendarEventID == "abc_20261209")
        #expect(session.orderedExercises.map(\.isDone) == [true, false])
        #expect(session.orderedExercises[0].setLines == [SetLine(weight: Decimal(string: "7.5"), reps: 8), SetLine(weight: 10, reps: 6)])
        #expect(session.orderedExercises[1].setLines.count == 1)
        let foods = try newContext.fetch(FetchDescriptor<FoodEntry>(sortBy: [SortDescriptor(\.date)]))
        #expect(foods.map(\.calories) == [600, nil])
        #expect(foods.map(\.grams) == [nil, Decimal(string: "250.5")])
        #expect(foods[0].protein == Decimal(string: "45.5"))
        #expect(try newContext.fetch(FetchDescriptor<BodyWeight>()).first?.kilograms == Decimal(string: "82.4"))
        let note = try #require(try NoteBook(context: newContext).note(for: "evt_20261209"))
        #expect(note.title == "Squash, again")
        #expect(note.orderedBlocks.map(\.text) == ["Bring: shoes, \"towel\"", "Book the court", "Call\nback"])
        #expect(note.orderedBlocks.map(\.isTodo) == [false, true, true])
        #expect(note.orderedBlocks.map(\.isDone) == [false, true, false])
        let todos = try newContext.fetch(FetchDescriptor<TodoItem>(sortBy: [SortDescriptor(\.created)]))
        #expect(todos.map(\.text) == ["Vitamins, \"D\"", "Call the bank"])
        #expect(todos.map(\.weekdays) == [[2, 4], []])
        #expect(todos[0].ticks.count == 1)
        #expect(todos[1].doneDay != nil && todos[0].doneDay == nil)
        _ = newContainer
    }

    /// A file from before trainings and diet were added.
    @Test func restoresAnOlderBackup() throws {
        let text = """
        type,date,amount,name,category,comment,card,source,cycle,anchor,active,symbol,colour,keywords,order,needsReview,rawAmount
        payment,2026-12-01T10:00:00Z,12.5,Lidl,Groceries,,Visa,automatic,,,,,,,,false,

        """
        let restored = try backup.restore(text)
        #expect(restored == Backup.Restored(payments: 1))
        #expect(try context.fetch(FetchDescriptor<Payment>()).first?.category?.name == "Groceries")
    }

    @Test func restoringTwiceAddsNothing() throws {
        try fill()
        let restored = try backup.restore(try backup.export())
        #expect(restored == Backup.Restored())
        #expect(try context.fetchCount(FetchDescriptor<Payment>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<MerchantRule>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<PlannedExercise>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<SessionExercise>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<SessionSet>()) == 3)
        #expect(try context.fetchCount(FetchDescriptor<NoteBlock>()) == 3)
        #expect(try context.fetchCount(FetchDescriptor<TodoTick>()) == 1)
    }

    @Test func aBadRowChangesNothing() throws {
        try fill()
        let text = try backup.export().replacingOccurrences(of: "186.4,", with: "lots,")
        let (newContainer, newContext) = try Self.database()
        #expect(throws: Backup.Failure.self) {
            try Backup(context: newContext, defaults: Self.emptyDefaults()).restore(text)
        }
        #expect(try newContext.fetchCount(FetchDescriptor<Payment>()) == 0)
        #expect(try newContext.fetchCount(FetchDescriptor<Training>()) == 0)
        #expect(try newContext.fetchCount(FetchDescriptor<SpendingCategory>()) == SeedCategories.all.count)
        #expect(try category("Groceries", in: newContext).monthlyBudget == nil)
        _ = newContainer
    }

    @Test(arguments: ["", "hello", "date,amount\n2026-12-02,5\n"])
    func refusesAnotherFile(text: String) {
        #expect(throws: Backup.Failure.notABackup) { try backup.restore(text) }
    }
}
