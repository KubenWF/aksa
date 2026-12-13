import SwiftUI

/// Names side by side, the chosen one on black.
struct BlockPicker<Choice: Hashable & RawRepresentable>: View where Choice.RawValue == String {
    @Binding var selection: Choice
    let choices: [Choice]
    let height: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            ForEach(choices, id: \.self) { choice in
                Button {
                    selection = choice
                } label: {
                    Text(choice.rawValue)
                        .font(Theme.grotesk(14))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 3)
                        .foregroundStyle(choice == selection ? Theme.paper : Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                        // Down to the screen's edge in the menu bar, but never up behind the clock.
                        .background(choice == selection ? Theme.ink : Theme.paper, ignoresSafeAreaEdges: .bottom)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice == selection ? .isSelected : [])
            }
        }
    }
}

/// A square to tick.
struct TickBox: View {
    let isOn: Bool

    private static let side: CGFloat = 34

    var body: some View {
        Rectangle()
            .fill(isOn ? Theme.ink : Theme.paper)
            .frame(width: Self.side, height: Self.side)
            .border(Theme.ink, width: Theme.hairline)
            .overlay {
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.pink)
                }
            }
    }
}

/// A small label, a control, and a hairline under it.
struct LabeledLine<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Theme.mono())
                .foregroundStyle(Theme.quiet)
            content
            Rectangle().fill(Theme.ink).frame(height: Theme.hairline)
        }
    }
}

/// What a sheet is, and the way out of it.
struct SheetHeader: View {
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Tag(text: title)
            Spacer()
            Button("Cancel") { dismiss() }
                .font(Theme.grotesk(16))
        }
    }
}

/// Arrows to the previous and next of something, the second one only while there is a next.
struct StepArrows: View {
    let unit: String
    let canGoForward: Bool
    let step: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.left", label: "Previous \(unit)") { step(-1) }
            arrow("chevron.right", label: "Next \(unit)") { step(1) }
                .disabled(!canGoForward)
                .opacity(canGoForward ? 1 : 0.3)
        }
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

extension View {
    /// Pink with corner marks, for a screen's main number.
    func onPinkBlock() -> some View {
        padding(Theme.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Theme.ink)
            .overlay { CropMarks().stroke(Theme.ink, lineWidth: Theme.hairline).padding(8) }
            .background(Theme.pink)
    }

    /// A list row on paper with the screens' margin.
    func paperRow() -> some View {
        listRowBackground(Theme.paper)
            .listRowSeparatorTint(Theme.mist)
            .listRowInsets(EdgeInsets(top: 12, leading: Theme.margin, bottom: 12, trailing: Theme.margin))
    }

    /// A list row that fills the width, as the pink blocks do.
    func blockRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Theme.paper)
    }
}

/// Numbers as text: shown and edited in the phone's own format, and read back leniently.
enum NumberText {
    static func of(_ number: Decimal?) -> String {
        number?.formatted(.number.grouping(.never)) ?? ""
    }

    static func of(_ number: Int?) -> String {
        number.map(String.init) ?? ""
    }

    static func whole(_ text: String) -> Int? {
        Int(text.filter { $0.isASCII && $0.isNumber })
    }

    /// "75 kg × 8", or only the part that is known.
    static func load(weight: Decimal?, reps: Int?) -> String {
        switch (weight, reps) {
        case let (weight?, reps?): "\(of(weight)) kg × \(reps)"
        case let (weight?, nil): "\(of(weight)) kg"
        case let (nil, reps?): "\(reps) reps"
        case (nil, nil): ""
        }
    }
}
