import SwiftUI

/// Guess a word one letter at a time from its definition. Six wrong letters and it's revealed. Endless; tracks a streak.
struct GuessView: View {
    @Environment(GameStore.self) private var store
    private let maxMisses = 6
    private let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]

    private enum Status { case play, won, lost }

    @State private var word: Word?
    @State private var round = 0
    @State private var guessed: Set<Character> = []
    @State private var misses = 0
    @State private var status = Status.play
    @State private var wins = 0
    @State private var streak = 0
    @State private var taps = 0

    var body: some View {
        GameScreen(Game.guess.title, celebrate: status == .won && streak > 0 && streak % 5 == 0) {
            if let w = word {
                HStack {
                    Text("Solved \(wins) · Streak \(streak)").contentTransition(.numericText())
                    Spacer()
                    HStack(spacing: 6) {
                        ForEach(0..<maxMisses, id: \.self) { i in
                            Circle()
                                .fill(i < maxMisses - misses ? Theme.coral : .white.opacity(0.22))
                                .frame(width: 12, height: 12)
                                .scaleEffect(i < maxMisses - misses ? 1 : 0.7)
                        }
                    }
                    .animation(Motion.bouncy, value: misses)
                    .accessibilityElement()
                    .accessibilityLabel("\(maxMisses - misses) wrong guesses left")
                }
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(0.85))

                puzzle(w)
                    .id(round)
                    .transition(Motion.advance)
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
        .sensoryFeedback(.error, trigger: misses) { old, new in new > old }
        .sensoryFeedback(.success, trigger: wins)
        .onAppear { if word == nil { nextWord() } }
    }

    private func puzzle(_ w: Word) -> some View {
        let letters = Array(w.w)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Which word means…").foregroundStyle(Theme.muted)
            Text(w.d).font(.title3.weight(.medium))

            HStack(spacing: 5) {
                ForEach(letters.indices, id: \.self) { i in
                    let c = letters[i]
                    ZStack {
                        if guessed.contains(c) {
                            TileView(letter: String(c), maxSize: 42)
                                .transition(Motion.pop)
                        } else if status == .lost {
                            TileView(letter: String(c), maxSize: 42, face: Theme.coral, ink: .white, base: Theme.coralDeep)
                                .transition(Motion.pop)
                        } else {
                            VStack {
                                Spacer(minLength: 0)
                                Capsule().fill(Theme.muted).frame(height: 3).padding(.bottom, 3)
                            }
                            .aspectRatio(1 / 1.12, contentMode: .fit)
                            .frame(maxWidth: 42)
                        }
                    }
                    .animation(Motion.bouncy.delay(status == .lost ? Double(i) * 0.04 : 0), value: guessed.contains(c) || status == .lost)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(status == .play ? "\(letters.count) letters" : w.w)

            if status == .play {
                VStack(spacing: 7) {
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: 5) {
                            ForEach(Array(row), id: \.self) { c in key(c, in: letters) }
                        }
                    }
                }
                .transition(.opacity)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text(status == .won
                         ? "Got it. Similar: \(w.s.joined(separator: ", "))."
                         : "Out of guesses. The word was \(w.w).")
                    Button("Next word") { Motion.animate { nextWord() } }.buttonStyle(FilledButton())
                }
                .transition(Motion.rise)
            }
        }
        .card()
    }

    private func key(_ c: Character, in letters: [Character]) -> some View {
        let used = guessed.contains(c)
        let hit = used && letters.contains(c)
        return Button { guess(c) } label: {
            Text(String(c).uppercased())
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .frame(maxWidth: 44, minHeight: 50)
                .foregroundStyle(hit ? Color.white : (used ? Theme.muted.opacity(0.6) : Theme.ink))
                .background(hit ? Theme.good : (used ? Theme.line.opacity(0.6) : Theme.option),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(used ? Color.clear : Theme.line).offset(y: 2))
                .animation(Motion.snappy, value: used)
        }
        .buttonStyle(PressableStyle(scale: 0.88))
        .disabled(used)
        .accessibilityLabel(String(c))
    }

    private func nextWord() {
        let previous = word?.w
        word = store.pick(1) { $0.w.count <= 10 && $0.w != previous }.first
        round += 1
        guessed = []
        misses = 0
        status = .play
    }

    private func guess(_ c: Character) {
        guard status == .play, let w = word, !guessed.contains(c) else { return }
        taps += 1
        let letters = Set(w.w)
        Motion.animate(Motion.snappy) {
            guessed.insert(c)
            if !letters.contains(c) { misses += 1 }
        }
        if letters.isSubset(of: guessed) {
            store.record(w.w, correct: misses < maxMisses / 2)
            store.recordBest(.guess, Double(streak + 1))
            Motion.animate(Motion.bouncy) {
                status = .won
                wins += 1
                streak += 1
            }
        } else if misses >= maxMisses {
            store.record(w.w, correct: false)
            Motion.animate(Motion.smooth) {
                status = .lost
                streak = 0
            }
        }
    }
}
