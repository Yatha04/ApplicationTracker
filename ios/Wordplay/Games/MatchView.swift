import SwiftUI

/// Five words, five synonyms. Tap one from each column to pair them (either side first).
/// Score is time plus 5 seconds per mistake; lower is better.
struct MatchView: View {
    @Environment(GameStore.self) private var store

    @State private var words: [Word] = []
    @State private var left: [Word] = []
    @State private var right: [Word] = []
    @State private var selLeft: Word?
    @State private var selRight: Word?
    @State private var done: Set<String> = []
    @State private var misses = 0
    @State private var started = Date()
    @State private var finished = false
    @State private var finalScore = 0
    @State private var finalSeconds = 0
    @State private var newBest = false
    @State private var shakeKeys: Set<String> = []
    @State private var shakes = 0
    @State private var taps = 0

    var body: some View {
        GameScreen(Game.match.title, celebrate: finished && newBest) {
            if finished {
                ResultCard(isBest: newBest,
                           score: "\(finalScore)s",
                           message: "\(finalSeconds)s on the clock plus 5s for each of \(misses) mistake\(misses == 1 ? "" : "s").",
                           review: words) {
                    Motion.animate { start() }
                }
                .transition(Motion.pop)
            } else {
                VStack(spacing: 8) {
                    HStack {
                        Text("Pairs \(done.count) of \(words.count) · Mistakes \(misses)")
                            .contentTransition(.numericText())
                        Spacer()
                        TimelineView(.periodic(from: started, by: 1)) { ctx in
                            Label("\(max(0, Int(ctx.date.timeIntervalSince(started))))s", systemImage: "timer")
                                .contentTransition(.numericText())
                        }
                    }
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.85))
                    ProgressBar(value: Double(done.count) / Double(max(1, words.count)), track: .white.opacity(0.22))
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Tap a word, then the synonym that matches it.").foregroundStyle(Theme.muted)
                    HStack(alignment: .top, spacing: 10) {
                        column(left, side: "L", selected: selLeft, label: { Text($0.w).font(.headline.weight(.heavy)) }, tap: tapLeft)
                        column(right, side: "R", selected: selRight, label: { Text($0.s.first ?? "").font(.headline) }, tap: tapRight)
                    }
                }
                .card()
                .transition(Motion.advance)
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
        .sensoryFeedback(.error, trigger: shakes)
        .sensoryFeedback(.success, trigger: done.count) { old, new in new > old }
        .onAppear { if words.isEmpty { start() } }
    }

    private func column(_ list: [Word], side: String, selected: Word?,
                        label: @escaping (Word) -> Text, tap: @escaping (Word) -> Void) -> some View {
        VStack(spacing: 10) {
            ForEach(list) { w in
                let isDone = done.contains(w.w)
                Button { tap(w) } label: { label(w).lineLimit(2).minimumScaleFactor(0.8) }
                    .buttonStyle(AnswerButton(state: isDone ? .correct : (selected == w ? .selected : .idle), minHeight: 58))
                    .disabled(isDone)
                    .opacity(isDone ? 0.55 : 1)
                    .scaleEffect(isDone ? 0.96 : 1)
                    .modifier(Shake(animatableData: shakeKeys.contains(side + w.w) ? CGFloat(shakes) : 0))
            }
        }
    }

    private func start() {
        words = store.pick(5)
        left = words.shuffled()
        right = words.shuffled()
        selLeft = nil
        selRight = nil
        done = []
        misses = 0
        started = Date()
        finished = false
        newBest = false
    }

    private func tapLeft(_ w: Word) {
        taps += 1
        Motion.animate(Motion.snappy) { selLeft = selLeft == w ? nil : w }
        evaluate()
    }

    private func tapRight(_ w: Word) {
        taps += 1
        Motion.animate(Motion.snappy) { selRight = selRight == w ? nil : w }
        evaluate()
    }

    private func evaluate() {
        guard let a = selLeft, let b = selRight else { return }
        if a == b {
            store.record(a.w, correct: true)
            Motion.animate(Motion.bouncy) {
                done.insert(a.w)
                selLeft = nil
                selRight = nil
            }
        } else {
            misses += 1
            store.record(a.w, correct: false, gentle: true)
            shakeKeys = ["L" + a.w, "R" + b.w]
            shake(&shakes)
            // Let the shake read before clearing the selection.
            Task {
                try? await Task.sleep(for: .milliseconds(320))
                Motion.animate(Motion.snappy) {
                    if selLeft == a { selLeft = nil }
                    if selRight == b { selRight = nil }
                }
            }
        }
        if done.count == words.count {
            finalSeconds = Int(Date().timeIntervalSince(started))
            finalScore = finalSeconds + misses * 5
            newBest = store.recordBest(.match, Double(finalScore))
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                Motion.animate { finished = true }
            }
        }
    }
}
