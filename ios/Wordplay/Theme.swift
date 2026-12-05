import SwiftUI
import UIKit

// Look: bone letter tiles on a cobalt game board, coral accent, green for right answers.
// Feel: everything responds to touch with a spring; nothing jumps, nothing waits on the network.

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
    static let sun = Color(hex: 0xFFC94A)
    static let panel = Color.dynamic(light: 0xF7F1E1, dark: 0x18224F)
    static let ink = Color.dynamic(light: 0x1C1A2B, dark: 0xEEF0FF)
    static let muted = Color.dynamic(light: 0x5B5872, dark: 0xA9B0D8)
    static let option = Color.dynamic(light: 0xFFFFFF, dark: 0x222D66)
    static let line = Color.dynamic(light: 0xE0D6BB, dark: 0x303C80)

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
}

// MARK: Motion

enum Motion {
    /// Taps, selections, tiles moving.
    static let snappy = Animation.spring(response: 0.3, dampingFraction: 0.78)
    /// Celebrations and things arriving.
    static let bouncy = Animation.spring(response: 0.42, dampingFraction: 0.62)
    /// Screens and cards changing.
    static let smooth = Animation.spring(response: 0.45, dampingFraction: 0.88)
    /// Button press-down.
    static let press = Animation.spring(response: 0.22, dampingFraction: 0.6)

    static var reduced: Bool { UIAccessibility.isReduceMotionEnabled }

    /// `withAnimation` that falls back to a short fade when Reduce Motion is on.
    static func animate(_ animation: Animation = smooth, _ body: () -> Void) {
        withAnimation(reduced ? .easeOut(duration: 0.18) : animation, body)
    }

    /// Slide in from the right, out to the left: used when a game moves to its next question.
    static var advance: AnyTransition {
        reduced ? AnyTransition.opacity : AnyTransition.asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity))
    }

    static var pop: AnyTransition {
        reduced ? AnyTransition.opacity : AnyTransition.scale(scale: 0.85).combined(with: .opacity)
    }

    static var rise: AnyTransition {
        reduced ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity)
    }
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

/// A word spelled in tiles on one line. With `animateIn`, the tiles drop in one after another.
struct TileRow: View {
    let word: String
    var maxSize: CGFloat = 48
    var animateIn = false
    @State private var shown = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(word.enumerated()), id: \.offset) { i, c in
                TileView(letter: String(c), maxSize: maxSize)
                    .offset(y: shown || !animateIn ? 0 : -18)
                    .opacity(shown || !animateIn ? 1 : 0)
                    .rotationEffect(.degrees(shown || !animateIn ? 0 : (i.isMultiple(of: 2) ? -8 : 8)))
                    .animation(Motion.reduced ? Animation.easeOut(duration: 0.2) : Motion.bouncy.delay(Double(i) * 0.05), value: shown)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(word)
        .onAppear { shown = true }
    }
}

// MARK: Buttons

/// Gives any button a springy press. Use for tiles, cards and anything not styled below.
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

struct FilledButton: ButtonStyle {
    var color: Color = Theme.coral
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(color, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.coralDeep).offset(y: configuration.isPressed ? 1 : 3))
            .offset(y: configuration.isPressed ? 2 : 0)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(Motion.press, value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

struct OutlineButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Theme.option, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line, lineWidth: 2))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(Motion.press, value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

enum AnswerState { case idle, selected, correct, wrong, dimmed }

/// Answer choices, match tiles and similar: colour shows right, wrong or selected, and changes smoothly.
struct AnswerButton: ButtonStyle {
    var state: AnswerState = .idle
    var minHeight: CGFloat = 54

    func makeBody(configuration: Configuration) -> some View {
        let fill: Color = switch state {
        case .correct: Theme.good
        case .wrong: Theme.coral
        default: Theme.option
        }
        let border: Color = switch state {
        case .correct: Theme.good
        case .wrong, .selected: Theme.coral
        default: Theme.line
        }
        let lifted = state == .selected || state == .correct
        return configuration.label
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .multilineTextAlignment(.leading)
            .foregroundStyle(state == .correct || state == .wrong ? Color.white : Theme.ink)
            .background(fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(border, lineWidth: state == .selected ? 3 : 2))
            .shadow(color: .black.opacity(lifted ? 0.18 : 0), radius: lifted ? 8 : 0, y: lifted ? 4 : 0)
            .scaleEffect(configuration.isPressed ? 0.97 : (state == .selected ? 1.02 : 1))
            .opacity(state == .dimmed ? 0.45 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .animation(Motion.snappy, value: state)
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
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.boardDeep).offset(y: 5))
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }

    /// iOS 18+: the tapped game tile zooms open into the game. Earlier iOS uses the normal push.
    @ViewBuilder func zoomSource(_ id: some Hashable, in ns: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) { matchedTransitionSource(id: id, in: ns) } else { self }
    }

    @ViewBuilder func zoomDestination(_ id: some Hashable, in ns: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) { navigationTransition(.zoom(sourceID: id, in: ns)) } else { self }
    }
}

struct Shake: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 7 * sin(animatableData * .pi * 4), y: 0))
    }
}

/// Runs a shake on `trigger` change; respects Reduce Motion.
func shake(_ count: inout Int) {
    if Motion.reduced { count += 1 } else { withAnimation(.linear(duration: 0.36)) { count += 1 } }
}

struct ProgressBar: View {
    let value: Double
    var marker: Double? = nil
    var track: Color = Theme.line
    var markerColor: Color = Theme.ink.opacity(0.6)

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(Theme.coral)
                    .frame(width: max(value > 0 ? 8 : 0, geo.size.width * min(1, max(0, value))))
                if let marker {
                    Capsule().fill(markerColor)
                        .frame(width: 3, height: geo.size.height + 8)
                        .offset(x: geo.size.width * marker - 1.5)
                }
            }
        }
        .frame(height: 8)
        .animation(Motion.smooth, value: value)
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}

/// Progress line shown on the board above a game's card, so it stays put while cards slide.
struct GameHeader: View {
    let left: String
    let right: String
    let value: Double

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(left)
                Spacer()
                Text(right).contentTransition(.numericText())
            }
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(.white.opacity(0.85))
            ProgressBar(value: value, track: .white.opacity(0.22))
        }
    }
}

struct MetaRow: View {
    let left: String
    let right: String
    var body: some View {
        HStack {
            Text(left).contentTransition(.numericText())
            Spacer()
            Text(right).contentTransition(.numericText())
        }
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .foregroundStyle(Theme.muted)
    }
}

struct MasteryDots: View {
    let level: Int
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { i in
                Circle().fill(i < level ? Theme.good : Theme.line)
                    .frame(width: 8, height: 8)
                    .scaleEffect(i < level ? 1 : 0.85)
            }
        }
        .animation(Motion.bouncy, value: level)
        .accessibilityElement()
        .accessibilityLabel("Mastery \(level) of 5")
    }
}

/// The shared frame for every game: cobalt background, inline title, mastered count, optional confetti.
struct GameScreen<Content: View>: View {
    let title: String
    let celebrate: Bool
    let content: Content
    @Environment(GameStore.self) private var store

    init(_ title: String, celebrate: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.celebrate = celebrate
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .padding(16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.white)
        .background(Theme.board.ignoresSafeArea())
        .overlay {
            if celebrate && !Motion.reduced {
                ConfettiView().ignoresSafeArea()
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.board, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text("\(store.masteredCount) mastered")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(value: Double(store.masteredCount)))
                    .animation(Motion.snappy, value: store.masteredCount)
            }
        }
    }
}

/// End-of-round card shared by the games. Arrives with a spring; the score pops in.
struct ResultCard: View {
    let isBest: Bool
    let score: String
    let message: String
    var review: [Word] = []
    let onAgain: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var shown = false

    var body: some View {
        VStack(spacing: 12) {
            Text(isBest ? "New personal best" : "Round complete")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isBest ? Theme.good : Theme.muted)
            Text(score)
                .font(Theme.display(64))
                .scaleEffect(shown || Motion.reduced ? 1 : 0.6)
                .opacity(shown ? 1 : 0)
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
        .sensoryFeedback(isBest ? SensoryFeedback.success : SensoryFeedback.impact(weight: .medium), trigger: shown)
        .onAppear { withAnimation(Motion.bouncy.delay(0.1)) { shown = true } }
    }
}

// MARK: Confetti

/// A short burst of falling paper in the app's colours. Draws on a Canvas, so it stays smooth.
struct ConfettiView: View {
    private struct Piece {
        let x: Double, delay: Double, speed: Double, sway: Double, phase: Double, spin: Double
        let w: Double, h: Double
        let color: Color
    }

    var duration: Double = 2.8
    @State private var start = Date()
    @State private var pieces: [Piece] = (0..<80).map { _ in
        Piece(x: .random(in: 0...1), delay: .random(in: 0...0.35), speed: .random(in: 0.75...1.25),
              sway: .random(in: 12...36), phase: .random(in: 0...(2 * .pi)), spin: .random(in: -7...7),
              w: .random(in: 6...10), h: .random(in: 10...16),
              color: [Theme.coral, Theme.tile, Theme.good, Theme.sun].randomElement() ?? Theme.coral)
    }

    @State private var finished = false

    var body: some View {
        if !finished {
            burst.task {
                try? await Task.sleep(for: .seconds(duration))
                finished = true
            }
        }
    }

    private var burst: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSince(start)
            Canvas { gc, size in
                let fade = max(0, min(1, (duration - t) / 0.6))
                guard fade > 0 else { return }
                for p in pieces {
                    let lt = t - p.delay
                    guard lt > 0 else { continue }
                    let y = -30 + (lt * 0.55 + lt * lt * 0.35) * size.height * p.speed
                    let x = p.x * size.width + sin(lt * 3 + p.phase) * p.sway
                    var g = gc
                    g.opacity = fade
                    g.translateBy(x: x, y: y)
                    g.rotate(by: .radians(lt * p.spin))
                    g.scaleBy(x: cos(lt * 5 + p.phase), y: 1)
                    g.fill(Path(roundedRect: CGRect(x: -p.w / 2, y: -p.h / 2, width: p.w, height: p.h), cornerRadius: 2),
                           with: .color(p.color))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
