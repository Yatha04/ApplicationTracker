import SwiftUI

/// Eight words. Tap shuffled tiles to spell the word that matches the clue. Tiles fly between the rows.
/// Hints place letters but halve the point.
struct ScrambleView: View {
    @Environment(GameStore.self) private var store
    @Namespace private var tiles
    private let total = 8

    private enum Status { case play, won, lost }

    @State private var items: [Word] = []
    @State private var index = 0
    @State private var score = 0.0
    @State private var pool: [Character] = []
    @State private var placed: [Int] = []
    @State private var hints = 0
    @State private var status = Status.play
    @State private var message = ""
    @State private var shakes = 0
    @State private var finished = false
    @State private var newBest = false

    private var current: Word? { items.indices.contains(index) ? items[index] : nil }

    var body: some View {
        GameScreen(Game.scramble.title, celebrate: finished && newBest) {
            if finished {
                ResultCard(isBest: newBest,
                           score: "\(GameStore.format(score))/\(items.count)",
                           message: "Hints count half. Words you gave up on come back more often.") {
                    Motion.animate { start() }
                }
                .transition(Motion.pop)
            } else if let w = current {
                GameHeader(left: "Word \(index + 1) of \(items.count)",
                           right: "Score \(GameStore.format(score))",
                           value: Double(index + (status == .play ? 0 : 1)) / Double(max(1, items.count)))
                board(w)
                    .id(index)
                    .transition(Motion.advance)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: placed.count)
        .sensoryFeedback(.error, trigger: shakes)
        .sensoryFeedback(.success, trigger: status == .won)
        .onAppear { if items.isEmpty { start() } }
    }

    private func board(_ w: Word) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Unscramble the word that means:").foregroundStyle(Theme.muted)
            Text(w.d).font(.title3.weight(.medium))

            // Answer row: placed tiles fly here from the row below.
            HStack(spacing: 6) {
                ForEach(0..<w.w.count, id: \.self) { k in
                    if k < placed.count {
                        let i = placed[k]
                        Button { remove(at: k) } label: { placedTile(pool[i], position: k) }
                            .buttonStyle(PressableStyle())
                            .disabled(status != .play)
                            .matchedGeometryEffect(id: "\(index)-\(i)", in: tiles)
                            .accessibilityLabel("Remove \(String(pool[i]))")
                    } else {
                        SlotView()
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .modifier(Shake(animatableData: CGFloat(shakes)))
            .padding(.vertical, 6)

            // Letters to choose from. Used tiles leave a faint outline, so nothing shifts.
            HStack(spacing: 6) {
                ForEach(pool.indices, id: \.self) { i in
                    if placed.contains(i) {
                        TileView(letter: String(pool[i]), maxSize: 46, face: Theme.line.opacity(0.5),
                                 ink: .clear, base: .clear)
                            .accessibilityHidden(true)
                    } else {
                        Button { place(i, for: w) } label: { TileView(letter: String(pool[i]), maxSize: 46) }
                            .buttonStyle(PressableStyle(scale: 0.9))
                            .matchedGeometryEffect(id: "\(index)-\(i)", in: tiles)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .opacity(status == .play ? 1 : 0.35)

            if !message.isEmpty {
                Text(message)
                    .id(message)
                    .transition(Motion.rise)
            }

            Group {
                if status == .play {
                    HStack(spacing: 10) {
                        Button("Hint") { hint(for: w) }
                            .buttonStyle(OutlineButton())
                            .disabled(hints >= w.w.count - 1)
                        Button("Give up") { giveUp(w) }
                            .buttonStyle(OutlineButton())
                    }
                } else {
                    Button(index + 1 < items.count ? "Next word" : "See score") { Motion.animate { next() } }
                        .buttonStyle(FilledButton())
                        .transition(Motion.rise)
                }
            }
        }
        .card()
    }

    private func placedTile(_ c: Character, position k: Int) -> some View {
        let face: Color = switch status {
        case .play: Theme.tile
        case .won: Theme.good
        case .lost: Theme.coral
        }
        let base: Color = switch status {
        case .play: Theme.tileBase
        case .won: Theme.goodDeep
        case .lost: Theme.coralDeep
        }
        return TileView(letter: String(c), maxSize: 46, face: face, ink: status == .play ? Theme.tileInk : .white, base: base)
            .animation(Motion.snappy.delay(Double(k) * 0.04), value: status)
            .keyframeAnimator(initialValue: 1.0, trigger: status == .won) { content, scale in
                content.scaleEffect(scale)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(1.0, duration: Double(k) * 0.04)
                    SpringKeyframe(1.18, duration: 0.14)
                    SpringKeyframe(1.0, duration: 0.3)
                }
            }
    }

    private func start() {
        items = store.pick(total) { $0.w.count <= 9 }
        index = 0
        score = 0
        finished = false
        newBest = false
        newWord()
    }

    private func newWord() {
        guard let w = current else { return }
        let letters = Array(w.w)
        var shuffled = letters.shuffled()
        if Set(letters).count > 1 {
            while shuffled == letters { shuffled = letters.shuffled() }
        }
        pool = shuffled
        placed = []
        hints = 0
        status = .play
        message = ""
    }

    private func place(_ i: Int, for w: Word) {
        guard status == .play, !placed.contains(i) else { return }
        Motion.animate(Motion.snappy) {
            placed.append(i)
            message = ""
        }
        guard placed.count == w.w.count else { return }
        if String(placed.map { pool[$0] }) == w.w {
            let earned = hints == 0 ? 1.0 : 0.5
            if hints == 0 { store.record(w.w, correct: true) } else { store.markPlayed() }
            Motion.animate(Motion.bouncy) {
                status = .won
                score += earned
                message = (hints == 0 ? "Solved." : "Solved with a hint: half a point.") + " Similar: \(w.s.joined(separator: ", "))."
            }
        } else {
            Motion.animate { message = "Not quite. Tap a placed tile to send it back." }
            shake(&shakes)
        }
    }

    private func remove(at k: Int) {
        guard status == .play, placed.indices.contains(k) else { return }
        Motion.animate(Motion.snappy) {
            placed.remove(at: k)
            message = ""
        }
    }

    /// Indices into `pool` that spell the first `count` letters of the word.
    private func solved(_ w: Word, count: Int) -> [Int] {
        var used = Set<Int>(), out: [Int] = []
        for ch in Array(w.w).prefix(count) {
            if let i = pool.indices.first(where: { pool[$0] == ch && !used.contains($0) }) {
                used.insert(i)
                out.append(i)
            }
        }
        return out
    }

    private func hint(for w: Word) {
        guard hints < w.w.count - 1 else { return }
        Motion.animate(Motion.snappy) {
            hints += 1
            placed = solved(w, count: hints)
            message = "First \(hints) letter\(hints == 1 ? "" : "s") placed. A solve now is worth half a point."
        }
    }

    private func giveUp(_ w: Word) {
        store.record(w.w, correct: false)
        Motion.animate(Motion.snappy) {
            status = .lost
            placed = solved(w, count: w.w.count)
            message = "The word was \(w.w). It will come back more often."
        }
    }

    private func next() {
        index += 1
        if index >= items.count {
            newBest = store.recordBest(.scramble, score)
            finished = true
        } else {
            newWord()
        }
    }
}
