import SwiftUI

/// Eight words. Tap shuffled tiles to spell the word that matches the clue. Hints place letters but halve the point.
struct ScrambleView: View {
    @Environment(GameStore.self) private var store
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
        GameScreen(Game.scramble.title) {
            if finished {
                ResultCard(isBest: newBest,
                           score: "\(GameStore.format(score))/\(items.count)",
                           message: "Hints count half. Words you gave up on come back more often.",
                           onAgain: start)
            } else if let w = current {
                VStack(alignment: .leading, spacing: 12) {
                    MetaRow(left: "Word \(index + 1) of \(items.count)", right: "Score \(GameStore.format(score))")
                    ProgressBar(value: Double(index) / Double(max(1, items.count)))
                    Text("Unscramble the word that means:").foregroundStyle(Theme.muted)
                    Text(w.d).font(.title3)

                    // Answer row
                    HStack(spacing: 6) {
                        ForEach(0..<w.w.count, id: \.self) { k in
                            if k < placed.count {
                                Button { remove(at: k) } label: { placedTile(pool[placed[k]]) }
                                    .buttonStyle(.plain)
                                    .disabled(status != .play)
                                    .accessibilityLabel("Remove \(String(pool[placed[k]]))")
                            } else {
                                SlotView()
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .modifier(Shake(animatableData: CGFloat(shakes)))
                    .padding(.vertical, 6)

                    // Letters to choose from
                    if status == .play {
                        HStack(spacing: 6) {
                            ForEach(pool.indices, id: \.self) { i in
                                Button { place(i, for: w) } label: { TileView(letter: String(pool[i]), maxSize: 46) }
                                    .buttonStyle(.plain)
                                    .opacity(placed.contains(i) ? 0 : 1)
                                    .disabled(placed.contains(i))
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }

                    if !message.isEmpty { Text(message) }

                    if status == .play {
                        HStack(spacing: 10) {
                            Button("Hint") { hint(for: w) }
                                .buttonStyle(OutlineButton())
                                .disabled(hints >= w.w.count - 1)
                            Button("Give up") { giveUp(w) }
                                .buttonStyle(OutlineButton())
                        }
                    } else {
                        Button(index + 1 < items.count ? "Next word" : "See score", action: next)
                            .buttonStyle(FilledButton())
                    }
                }
                .card()
            }
        }
        .sensoryFeedback(.error, trigger: shakes)
        .onAppear { if items.isEmpty { start() } }
    }

    @ViewBuilder private func placedTile(_ c: Character) -> some View {
        switch status {
        case .play: TileView(letter: String(c), maxSize: 46)
        case .won: TileView(letter: String(c), maxSize: 46, face: Theme.good, ink: .white, base: Theme.goodDeep)
        case .lost: TileView(letter: String(c), maxSize: 46, face: Theme.coral, ink: .white, base: Theme.coralDeep)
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
        placed.append(i)
        message = ""
        guard placed.count == w.w.count else { return }
        if String(placed.map { pool[$0] }) == w.w {
            status = .won
            score += hints == 0 ? 1 : 0.5
            if hints == 0 { store.record(w.w, correct: true) } else { store.markPlayed() }
            message = (hints == 0 ? "Solved." : "Solved with a hint: half a point.") + " Similar: \(w.s.joined(separator: ", "))."
        } else {
            message = "Not quite. Tap a placed tile to take it back."
            withAnimation(.linear(duration: 0.35)) { shakes += 1 }
        }
    }

    private func remove(at k: Int) {
        guard status == .play, placed.indices.contains(k) else { return }
        placed.remove(at: k)
        message = ""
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
        hints += 1
        placed = solved(w, count: hints)
        message = "First \(hints) letter\(hints == 1 ? "" : "s") placed. A solve now is worth half a point."
    }

    private func giveUp(_ w: Word) {
        status = .lost
        placed = solved(w, count: w.w.count)
        store.record(w.w, correct: false)
        message = "The word was \(w.w). It will come back more often."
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
