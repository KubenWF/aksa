import SwiftUI

/// Aksa's look: near-black on near-white with pink, a tight grotesk for what matters, a small mono
/// for labels and numbers, square corners and hairlines.
enum Theme {
    static let paper = Color(hex: 0xFEFEFE)
    static let ink = Color(hex: 0x1E1E1E)
    static let pink = Color(hex: 0xF386A1)
    static let mist = Color(hex: 0xDEDEDE)
    static let quiet = Color(hex: 0x6B6B6B)

    static let margin: CGFloat = 20
    static let hairline: CGFloat = 1

    /// Helvetica Neue comes with iOS, so nothing has to be shipped or licensed.
    static func grotesk(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("HelveticaNeue-Medium", size: size, relativeTo: style)
    }

    static func text(_ size: CGFloat = 16, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("HelveticaNeue", size: size, relativeTo: style)
    }

    static func mono(_ size: CGFloat = 12, relativeTo style: Font.TextStyle = .caption) -> Font {
        .custom("JetBrainsMono-Regular", size: size, relativeTo: style)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension View {
    /// A large headline, its letters drawn close together.
    func headline(_ size: CGFloat) -> some View {
        font(Theme.grotesk(size, relativeTo: .largeTitle))
            .tracking(-size * 0.04)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
    }

    /// A list or form on plain paper, without the system's grey cards.
    func onPaper() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.paper)
            .font(Theme.text())
    }

    /// A form on paper whose rows line up with the other screens' margin: the form pads each row
    /// itself, so only the rest is added.
    func formOnPaper() -> some View {
        onPaper().contentMargins(.horizontal, Theme.margin - 16, for: .scrollContent)
    }

    func listHeaderInsets() -> some View {
        listRowInsets(EdgeInsets(top: 16, leading: Theme.margin, bottom: 8, trailing: Theme.margin))
    }

    func underlinedLink() -> some View {
        font(Theme.grotesk(16))
            .padding(.bottom, 2)
            .overlay(alignment: .bottom) { Rectangle().frame(height: 2) }
    }
}

/// A screen's name, large, with an optional action on the right.
struct ScreenHeader<Action: View>: View {
    let title: String
    @ViewBuilder let action: Action

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .headline(46)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            action
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, Theme.margin)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .background(Theme.paper)
    }
}

/// A small label over a hairline, which opens a section.
struct SectionLabel: View {
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Theme.mono())
                .foregroundStyle(Theme.quiet)
            Rectangle()
                .fill(Theme.ink)
                .frame(height: Theme.hairline)
        }
        .textCase(nil)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A short explanation under a section.
struct Footnote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(Theme.mono(11))
            .foregroundStyle(Theme.quiet)
    }
}

/// Mono text on a solid box.
struct Tag: View {
    let text: String
    var foreground = Theme.paper
    var background = Theme.ink

    var body: some View {
        Text(text)
            .font(Theme.mono())
            .foregroundStyle(foreground)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(background)
    }
}

/// How much of a budget is used: a hairline with a square marker that moves right as it is spent.
struct BudgetLine: View {
    let spent: Decimal
    let budget: Decimal

    private static let marker: CGFloat = 9

    var body: some View {
        GeometryReader { area in
            ZStack(alignment: .leading) {
                Rectangle().frame(height: Theme.hairline)
                Rectangle()
                    .frame(width: Self.marker, height: Self.marker)
                    .offset(x: (area.size.width - Self.marker) * fraction)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: Self.marker)
        .accessibilityElement()
        .accessibilityLabel("Budget used")
        .accessibilityValue(Text(Double(fraction), format: .percent.precision(.fractionLength(0))))
    }

    private var fraction: CGFloat {
        guard budget > 0 else { return spent > 0 ? 1 : 0 }
        return min(1, max(0, CGFloat(truncating: (spent / budget) as NSNumber)))
    }
}

/// Small marks in the four corners, as on a print sheet.
struct CropMarks: Shape {
    var length: CGFloat = 8

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (x, inward) in [(rect.minX, length), (rect.maxX, -length)] {
            for (y, down) in [(rect.minY, length), (rect.maxY, -length)] {
                path.move(to: CGPoint(x: x + inward, y: y))
                path.addLine(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x, y: y + down))
            }
        }
        return path
    }
}

/// The one main action of a sheet.
struct BlockButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.grotesk(18))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .foregroundStyle(isEnabled ? Theme.paper : Theme.quiet)
            .background(isEnabled ? Theme.ink : Theme.mist)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// What a screen says when it has nothing to show.
struct EmptyNote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(Theme.mono(13))
            .foregroundStyle(Theme.quiet)
            .multilineTextAlignment(.center)
            .padding(40)
    }
}
