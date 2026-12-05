import SwiftUI

/// Ten questions. Even questions show a word and ask for its meaning; odd ones show a meaning and ask for the word.
/// A right answer moves on by itself after a beat; a wrong one waits so you can read the explanation.
struct QuizView: View {
    @Environment(GameStore.self) private var store
    private let total = 10

    @State private var items: [Word] = []
    @State private var index = 0
    @State private var score = 0
    @State private var options: [Word] = []
    @State private var chosen: Word?
    @State private var finished = false
    @State private var newBest = false
    @State private var misses = 0
    @State private var taps = 0

    private var current: Word? { items.indices.contains(index) ? items[index] : nil }
    private var askMeaning: Bool { index % 2 == 0 }

    var body: some View {
        GameScreen(Game.quiz.title, celebrate: finished && newBest) {
            if finished {
                ResultCard(isBest: newBest, score: "\(score)/\(items.count)", message: verdict) {
                    Motion.animate { start() }
                }
                .transition(Motion.pop)
            } else if let w = current {
                GameHeader(left: "Question \(index + 1) of \(items.count)",
                           right: "Score \(score)",
                           value: Double(index + (chosen == nil ? 0 : 1)) / Double(max(1, items.count)))
                question(w)
                    .id(index)
                    .transition(Motion.advance)
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
        .sensoryFeedback(.error, trigger: misses)
        .sensoryFeedback(.success, trigger: score) { old, new in new > old }
        .onAppear { if items.isEmpty { start() } }
    }

    private func question(_ w: Word) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if askMeaning {
                Text("What does this word mean?").foregroundStyle(Theme.muted)
                Text(w.w).font(Theme.display(38)).minimumScaleFactor(0.6).lineLimit(1)
            } else {
                Text("Which word means…").foregroundStyle(Theme.muted)
                Text(w.d).font(.title3.weight(.medium))
            }
            VStack(spacing: 10) {
                ForEach(options) { o in
                    Button { answer(o, for: w) } label: {
                        HStack(alignment: .firstTextBaseline) {
                            Text(askMeaning ? o.d : o.w)
                                .font(askMeaning ? .body : .title3.weight(.heavy))
                            Spacer(minLength: 8)
                            if let c = chosen, o == w || o == c {
                                Image(systemName: o == w ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .font(.title3)
                                    .transition(Motion.pop)
                            }
                        }
                    }
                    .buttonStyle(AnswerButton(state: state(for: o, answer: w)))
                    .disabled(chosen != nil)
                }
            }
            if let c = chosen {
                VStack(alignment: .leading, spacing: 12) {
                    (Text(c == w ? "Correct. " : "Not quite. ").bold()
                     + Text(w.w).bold()
                     + Text(": \(w.d). Similar: \(w.s.joined(separator: ", ")).")
                    )
                    if c != w {
                        Button(index + 1 < items.count ? "Next question" : "See score") { Motion.animate { next() } }
                            .buttonStyle(FilledButton())
                    }
                }
                .padding(.top, 4)
                .transition(Motion.rise)
            }
        }
        .card()
    }

    private var verdict: String {
        switch score {
        case 10...: "Perfect round."
        case 8...: "Sharp work."
        case 5...: "Solid. The ones you missed will come up more often."
        default: "Keep going. Missed words come back more often until they stick."
        }
    }

    private func state(for o: Word, answer w: Word) -> AnswerState {
        guard let c = chosen else { return .idle }
        if o == w { return .correct }
        if o == c { return .wrong }
        return .dimmed
    }

    private func start() {
        items = store.pick(total)
        index = 0
        score = 0
        chosen = nil
        finished = false
        newBest = false
        makeOptions()
    }

    private func makeOptions() {
        guard let w = current else { return }
        options = ([w] + store.distractors(3, for: w)).shuffled()
    }

    private func answer(_ o: Word, for w: Word) {
        guard chosen == nil else { return }
        taps += 1
        let ok = o == w
        Motion.animate(Motion.snappy) {
            chosen = o
            if ok { score += 1 }
        }
        if !ok { misses += 1 }
        store.record(w.w, correct: ok)
        if ok {
            let at = index
            Task {
                try? await Task.sleep(for: .milliseconds(950))
                guard index == at, chosen != nil, !finished else { return }
                Motion.animate { next() }
            }
        }
    }

    private func next() {
        index += 1
        chosen = nil
        if index >= items.count {
            newBest = store.recordBest(.quiz, Double(score))
            finished = true
        } else {
            makeOptions()
        }
    }
}
