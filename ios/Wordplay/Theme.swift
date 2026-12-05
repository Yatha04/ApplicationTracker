import SwiftUI

// Look: bone letter tiles on a cobalt game board, coral accent, green for right answers.

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        let l = UIColor(Color(hex: light)), d = UIColor(Color(hex: dark))
        return Color(UIColor { $0.userInterfaceStyle == .dark ? d : l })
    }
}

enum Theme {
    static let board = Color.dynamic(light: 0x2547D0, dark: 0x0E1745)
    static let boardDeep = Color.dynamic(light: 0x1C39B0, dark: 0x0A1135)
    static let tile = Color(hex: 0xF7F1E1)
    static let tileInk = Color(hex: 0x1C1A2B)
    static let tileBase = Color(hex: 0xCBBF9C)
    static let coral = Color(hex: 0xFF6B5A)
    static let coralDeep = Color(hex: 0xB8473A)
    static let good = Color(hex: 0x1B9A5C)
    static let goodDeep = Color(hex: 0x136B40)
    static let panel = Color.dynamic(light: 0xF7F1E1, dark: 0x18224F)
    static let ink = Color.dynamic(light: 0x1C1A2B, dark: 0xEEF0FF)
    static let muted = Color.dynamic(light: 0x5B5872, dark: 0xA9B0D8)
    static let option = Color.dynamic(light: 0xFFFFFF, dark: 0x222D66)
    static let line = Color.dynamic(light: 0xE0D6BB, dark: 0x303C80)

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
}

// MARK: Tiles

/// A single letter tile. It shrinks to fit the space it is offered, up to `maxSize` wide.
struct TileView: View {
    let letter: String
    var maxSize: CGFloat = 48
    var face: Color = Theme.tile
    var ink: Color = Theme.tileInk
    var base: Color = Theme.tileBase

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(base).offset(y: 3)
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(face)
            Text(letter.uppercased())
                .font(Theme.display(64))
                .minimumScaleFactor(0.1)
                .lineLimit(1)
                .padding(.horizontal, 3)
                .padding(.vertical, 5)
                .foregroundStyle(ink)
        }
        .aspectRatio(1 / 1.12, contentMode: .fit)
        .frame(maxWidth: maxSize)
        .padding(.bottom, 3)
    }
}

/// An empty, dashed tile-shaped space.
struct SlotView: View {
    var maxSize: CGFloat = 46
    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
            .aspectRatio(1 / 1.12, contentMode: .fit)
            .frame(maxWidth: maxSize)
            .padding(.bottom, 3)
    }
}

/// A word spelled in tiles on one line, shrinking tiles for long words.
struct TileRow: View {
    let word: String
    var maxSize: CGFloat = 48
    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(word.enumerated()), id: \.offset) { _, c in
                TileView(letter: String(c), maxSize: maxSize)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(word)
    }
}

// MARK: Buttons

struct FilledButton: ButtonStyle {
    var color: Color = Theme.coral
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(color, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct OutlineButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Theme.option, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line, lineWidth: 2))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
    }
}

enum AnswerState { case idle, selected, correct, wrong, dimmed }

/// Answer choices, match tiles and similar: colour shows right, wrong or selected.
struct AnswerButton: ButtonStyle {
    var state: AnswerState = .idle
    var minHeight: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        let fill: Color = switch state {
        case .correct: Theme.good
        case .wrong: Theme.coral
        default: Theme.option
        }
        let border: Color = switch state {
        case .correct: Theme.good
        case .wrong: Theme.coral
        case .selected: Theme.coral
        default: Theme.line
        }
        return configuration.label
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .multilineTextAlignment(.leading)
            .foregroundStyle(state == .correct || state == .wrong ? Color.white : Theme.ink)
            .background(fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(border, lineWidth: state == .selected ? 3 : 2))
            .opacity(state == .dimmed ? 0.5 : (configuration.isPressed ? 0.85 : 1))
            .contentShape(Rectangle())
    }
}

// MARK: Layout pieces

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Theme.ink)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.boardDeep).offset(y: 5))
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }
}

struct Shake: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 7 * sin(animatableData * .pi * 4), y: 0))
    }
}

struct ProgressBar: View {
    let value: Double
    var marker: Double? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line)
                Capsule().fill(Theme.coral).frame(width: geo.size.width * min(1, max(0, value)))
                if let marker {
                    Rectangle().fill(Theme.ink.opacity(0.6))
                        .frame(width: 2, height: geo.size.height + 6)
                        .offset(x: geo.size.width * marker - 1)
                }
            }
        }
        .frame(height: 8)
        .animation(.easeOut(duration: 0.3), value: value)
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}

struct MetaRow: View {
    let left: String
    let right: String
    var body: some View {
        HStack {
            Text(left)
            Spacer()
            Text(right)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.muted)
    }
}

struct MasteryDots: View {
    let level: Int
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { i in
                Circle().fill(i < level ? Theme.good : Theme.line).frame(width: 8, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Mastery \(level) of 5")
    }
}

/// The shared frame for every game: cobalt background, inline title, mastered count.
struct GameScreen<Content: View>: View {
    let title: String
    let content: Content
    @Environment(GameStore.self) private var store

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .padding(16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .background(Theme.board.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.board, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text("\(store.masteredCount) mastered")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
        }
    }
}

/// End-of-round card shared by the games.
struct ResultCard: View {
    let isBest: Bool
    let score: String
    let message: String
    var review: [Word] = []
    let onAgain: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            Text(isBest ? "New personal best" : "Round complete")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isBest ? Theme.good : Theme.muted)
            Text(score).font(Theme.display(64))
            Text(message).multilineTextAlignment(.center)
            if !review.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(review) { w in
                        (Text(w.w).bold() + Text(": " + w.s.joined(separator: ", ")))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 10) {
                Button("Play again", action: onAgain).buttonStyle(FilledButton())
                Button("All games") { dismiss() }.buttonStyle(OutlineButton())
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .card()
    }
}
