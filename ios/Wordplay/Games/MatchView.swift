import SwiftUI

/// Five words, five synonyms. Tap one from each column to pair them. Score is time plus 5 seconds per mistake; lower is better.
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

    var body: some View {
        GameScreen(Game.match.title) {
            if finished {
                ResultCard(isBest: newBest,
                           score: "\(finalScore)s",
                           message: "\(finalSeconds)s on the clock plus 5s for each of \(misses) mistake\(misses == 1 ? "" : "s").",
                           review: words,
                           onAgain: start)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        MetaRow(left: "Pairs \(done.count) of \(words.count) · Mistakes \(misses)", right: "")
                        TimelineView(.periodic(from: started, by: 1)) { ctx in
                            Text("\(Int(ctx.date.timeIntervalSince(started)))s")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    ProgressBar(value: Double(done.count) / Double(max(1, words.count)))
                    Text("Tap a word, then the synonym that matches it.").foregroundStyle(Theme.muted)
                    HStack(alignment: .top, spacing: 10) {
                        VStack(spacing: 10) {
                            ForEach(left) { w in
                                Button { tapLeft(w) } label: { Text(w.w).font(.headline.weight(.heavy)) }
                                    .buttonStyle(AnswerButton(state: state(w, selected: selLeft), minHeight: 56))
                                    .disabled(done.contains(w.w))
                                    .modifier(Shake(animatableData: shakeKeys.contains("L" + w.w) ? CGFloat(shakes) : 0))
                            }
                        }
                        VStack(spacing: 10) {
                            ForEach(right) { w in
                                Button { tapRight(w) } label: { Text(w.s.first ?? "").font(.headline) }
                                    .buttonStyle(AnswerButton(state: state(w, selected: selRight), minHeight: 56))
                                    .disabled(done.contains(w.w))
                                    .modifier(Shake(animatableData: shakeKeys.contains("R" + w.w) ? CGFloat(shakes) : 0))
                            }
                        }
                    }
                }
                .card()
            }
        }
        .sensoryFeedback(.error, trigger: shakes)
        .sensoryFeedback(.success, trigger: done.count)
        .onAppear { if words.isEmpty { start() } }
    }

    private func state(_ w: Word, selected: Word?) -> AnswerState {
        if done.contains(w.w) { return .correct }
        return selected == w ? .selected : .idle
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
        selLeft = selLeft == w ? nil : w
        evaluate()
    }

    private func tapRight(_ w: Word) {
        selRight = selRight == w ? nil : w
        evaluate()
    }

    private func evaluate() {
        guard let a = selLeft, let b = selRight else { return }
        if a == b {
            done.insert(a.w)
            store.record(a.w, correct: true)
        } else {
            misses += 1
            store.record(a.w, correct: false, gentle: true)
            shakeKeys = ["L" + a.w, "R" + b.w]
            withAnimation(.linear(duration: 0.35)) { shakes += 1 }
        }
        selLeft = nil
        selRight = nil
        if done.count == words.count {
            finalSeconds = Int(Date().timeIntervalSince(started))
            finalScore = finalSeconds + misses * 5
            newBest = store.recordBest(.match, Double(finalScore))
            finished = true
        }
    }
}
