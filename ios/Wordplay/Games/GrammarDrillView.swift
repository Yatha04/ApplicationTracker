import SwiftUI

/// Up to ten grammar questions, mixed across unlocked rules or limited to one topic.
/// Every answer shows the corrected sentence and a one-line reason. The end screen reviews what you missed.
struct GrammarDrillView: View {
    let topic: String?
    @Environment(GameStore.self) private var store

    @State private var items: [GrammarItem] = []
    @State private var index = 0
    @State private var score = 0
    @State private var options: [String] = []
    @State private var chosen: String?
    @State private var missed: [GrammarItem] = []
    @State private var finished = false
    @State private var newBest = false
    @State private var misses = 0
    @State private var taps = 0

    private var current: GrammarItem? { items.indices.contains(index) ? items[index] : nil }

    var body: some View {
        GameScreen(topic ?? Game.grammar.title, celebrate: finished && newBest) {
            if finished {
                ResultCard(isBest: newBest, score: "\(score)/\(items.count)", message: verdict) {
                    Motion.animate { start() }
                }
                .transition(Motion.pop)
                if !missed.isEmpty {
                    review.transition(Motion.rise)
                }
            } else if let item = current {
                GameHeader(left: "Question \(index + 1) of \(items.count)",
                           right: "Score \(score)",
                           value: Double(index + (chosen == nil ? 0 : 1)) / Double(max(1, items.count)))
                question(item)
                    .id(index)
                    .transition(Motion.advance)
            } else {
                Text("No questions here yet.").frame(maxWidth: .infinity).padding(.top, 40)
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
        .sensoryFeedback(.error, trigger: misses)
        .sensoryFeedback(.success, trigger: score) { old, new in new > old }
        .onAppear { if items.isEmpty { start() } }
    }

    // MARK: Question

    private func question(_ item: GrammarItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(item.topic)
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.coral)

            if item.isBlank {
                Text("Fill in the blank").foregroundStyle(Theme.muted)
                sentence(item).font(.title3.weight(.medium))
            } else {
                Text(item.prompt).foregroundStyle(Theme.muted)
            }

            VStack(spacing: 10) {
                ForEach(options, id: \.self) { o in
                    Button { answer(o, for: item) } label: {
                        HStack(alignment: .firstTextBaseline) {
                            Text(o).font(item.isBlank ? .title3.weight(.heavy) : .body)
                            Spacer(minLength: 8)
                            if let c = chosen, o == item.answer || o == c {
                                Image(systemName: o == item.answer ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .font(.title3)
                                    .transition(Motion.pop)
                            }
                        }
                    }
                    .buttonStyle(AnswerButton(state: state(for: o, item: item)))
                    .disabled(chosen != nil)
                }
            }

            if let c = chosen {
                explanation(item, correct: c == item.answer)
                    .transition(Motion.rise)
                Button(index + 1 < items.count ? "Next question" : "See score") { Motion.animate { next() } }
                    .buttonStyle(FilledButton())
                    .transition(Motion.rise)
            }
        }
        .card()
    }

    /// The prompt with its blank shown as a gap, then filled in once you've answered.
    private func sentence(_ item: GrammarItem) -> Text {
        let parts = item.prompt.components(separatedBy: "___")
        let before = Text(parts.first ?? "")
        let after = Text(parts.count > 1 ? parts[1] : "")
        guard let c = chosen else {
            return before + Text(" ______ ").foregroundColor(Theme.muted) + after
        }
        if c == item.answer {
            return before + Text(item.answer).bold().foregroundColor(Theme.good) + after
        }
        return before + Text(c).strikethrough().foregroundColor(Theme.coral) + Text(" ")
            + Text(item.answer).bold().foregroundColor(Theme.good) + after
    }

    private func explanation(_ item: GrammarItem, correct: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(correct ? "Correct" : "Not quite")
                .font(.headline.weight(.heavy))
                .foregroundStyle(correct ? Theme.good : Theme.coral)
            if !item.isBlank && !correct {
                Text(item.answer).italic()
            }
            Text(item.why)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((correct ? Theme.good : Theme.coral).opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Review

    private var review: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Worth another look").font(.headline.weight(.heavy))
            ForEach(missed) { item in
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.topic).font(.footnote.weight(.bold)).foregroundStyle(Theme.coral)
                    Text(item.correctSentence).font(.body.weight(.semibold))
                    Text(item.why).font(.subheadline).foregroundStyle(Theme.muted)
                }
                if item != missed.last { Divider() }
            }
        }
        .card()
    }

    // MARK: Logic

    private var verdict: String {
        let total = max(1, items.count)
        let share = Double(score) / Double(total)
        if share == 1 { return "Perfect. Every rule right." }
        if share >= 0.8 { return "Sharp work. Questions you miss come back more often." }
        if share >= 0.5 { return "Solid. Read the explanations below, then try again." }
        return "Keep at it. Each rule gets easier the second time."
    }

    private func state(for o: String, item: GrammarItem) -> AnswerState {
        guard let c = chosen else { return .idle }
        if o == item.answer { return .correct }
        if o == c { return .wrong }
        return .dimmed
    }

    private func start() {
        let pool = store.pickGrammar(10, topic: topic)
        items = pool
        index = 0
        score = 0
        chosen = nil
        missed = []
        finished = false
        newBest = false
        makeOptions()
    }

    private func makeOptions() {
        guard let item = current else { return }
        // Two-choice questions keep a stable order (it reads better); longer lists are shuffled.
        let all = [item.answer] + item.wrong
        options = all.count <= 2 && item.isBlank ? all.sorted() : all.shuffled()
    }

    private func answer(_ o: String, for item: GrammarItem) {
        guard chosen == nil else { return }
        taps += 1
        let ok = o == item.answer
        Motion.animate(Motion.snappy) {
            chosen = o
            if ok { score += 1 }
        }
        if !ok {
            misses += 1
            missed.append(item)
        }
        store.record(item, correct: ok)
    }

    private func next() {
        index += 1
        chosen = nil
        if index >= items.count {
            if topic == nil && items.count == 10 {
                newBest = store.recordBest(.grammar, Double(score))
            }
            finished = true
        } else {
            makeOptions()
        }
    }
}

/// Every unlocked grammar topic with how much of it you've mastered. Tap one to drill just that rule.
struct GrammarTopicsView: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        GameScreen("Grammar topics") {
            NavigationLink(value: Route.grammarDrill(nil)) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mixed drill").font(.headline.weight(.heavy))
                        Text("Ten questions from every topic below").font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                }
                .card()
            }
            .buttonStyle(PressableStyle())

            ForEach(store.grammarTopics, id: \.topic) { t in
                NavigationLink(value: Route.grammarDrill(t.topic)) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(t.topic).font(.headline.weight(.heavy))
                            if t.newest {
                                Text("New")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Theme.coral, in: Capsule())
                            }
                            Spacer()
                            Text("\(t.mastered) / \(t.total)")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(t.mastered == t.total ? Theme.good : Theme.muted)
                        }
                        ProgressBar(value: Double(t.mastered) / Double(max(1, t.total)))
                    }
                    .card()
                }
                .buttonStyle(PressableStyle())
            }
        }
    }
}
