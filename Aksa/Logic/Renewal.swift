import Foundation

enum BillingCycle: String, Codable, CaseIterable {
    case monthly
    case yearly

    var component: Calendar.Component {
        switch self {
        case .monthly: .month
        case .yearly: .year
        }
    }
}

/// The dates a subscription is paid on, counted from one known payment date. Counting from that date
/// rather than from the last payment keeps the 31st: 31 January, 28 February, 31 March.
struct Renewal {
    let anchor: Date
    let cycle: BillingCycle
    let calendar: Calendar

    /// The first payment date later than `date`.
    func next(after date: Date) -> Date {
        var count = 0
        while true {
            guard let payment = calendar.date(byAdding: cycle.component, value: count, to: anchor) else { return anchor }
            if payment > date { return payment }
            count += 1
        }
    }

    /// The payment dates from `first`, itself one of them, up to but not including `end`.
    func dates(from first: Date, before end: Date) -> [Date] {
        var dates: [Date] = []
        var date = first
        while date < end {
            dates.append(date)
            let following = next(after: date)
            guard following > date else { break }
            date = following
        }
        return dates
    }
}
