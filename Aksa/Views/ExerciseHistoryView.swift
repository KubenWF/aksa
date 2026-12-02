import Charts
import SwiftData
import SwiftUI

/// Every time an exercise was done, as a line and a list.
struct ExerciseHistoryView: View {
    let name: String

    @Query(filter: #Predicate<SessionExercise> { $0.isDone }) private var doneExercises: [SessionExercise]
    @Environment(\.dismiss) private var dismiss

    private static let chartHeight: CGFloat = 160

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Tag(text: "History")
                    Spacer()
                    Button("Close") { dismiss() }
                        .font(Theme.grotesk(16))
                }
                Text(name)
                    .headline(36)
                if records.isEmpty {
                    Text("Not done yet. Tick it in a training and it appears here.")
                        .foregroundStyle(Theme.quiet)
                } else {
                    if records.count > 1 { chart }
                    VStack(alignment: .leading, spacing: 14) {
                        SectionLabel(title: "Done")
                        ForEach(Array(records.reversed().enumerated()), id: \.offset) { _, record in
                            HStack {
                                Text(record.date, format: .dateTime.day().month(.wide).year())
                                Spacer()
                                Text(NumberText.load(weight: record.weight, reps: record.reps))
                                    .font(Theme.mono(14))
                            }
                        }
                    }
                }
            }
            .padding(Theme.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .font(Theme.text())
        .tint(Theme.ink)
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: showsWeight ? "Weight, kg" : "Reps")
            TrendChart(points: records.compactMap { record in
                let value = showsWeight ? record.weight : record.reps.map { Decimal($0) }
                return value.map { TrendChart.Point(date: record.date, value: $0) }
            })
            .frame(height: Self.chartHeight)
        }
    }

    private var showsWeight: Bool {
        records.contains { $0.weight != nil }
    }

    private var records: [DoneExercise] {
        let done = doneExercises.compactMap { exercise in
            exercise.session.map {
                DoneExercise(date: $0.date, name: exercise.name, weight: exercise.weight, reps: exercise.reps)
            }
        }
        return ExerciseHistory.records(of: name, in: done)
    }
}

/// A value over time: a thin line with square points.
struct TrendChart: View {
    struct Point: Identifiable {
        let id = UUID()
        let date: Date
        let value: Decimal
    }

    let points: [Point]

    var body: some View {
        Chart(points) { point in
            LineMark(x: .value("Date", point.date), y: .value("Value", number(point.value)))
                .foregroundStyle(Theme.ink)
                .lineStyle(StrokeStyle(lineWidth: 1))
            PointMark(x: .value("Date", point.date), y: .value("Value", number(point.value)))
                .foregroundStyle(Theme.ink)
                .symbol(.square)
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisValueLabel(format: .dateTime.day().month())
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.quiet)
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Theme.mist)
                AxisValueLabel()
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.quiet)
            }
        }
    }

    private func number(_ value: Decimal) -> Double {
        Double(truncating: value as NSNumber)
    }
}
