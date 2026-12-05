import SwiftUI

/// Guess a word one letter at a time from its definition. Six wrong letters and it's revealed. Endless; tracks a streak.
struct GuessView: View {
    @Environment(GameStore.self) private var store
    private let maxMisses = 6
    private let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]

    private enum Status { case play, won, lost }

    @State private var word: Word?
    @State private var guessed: Set<Character> = []
    @State private var misses = 0
    @State private var status = Status.play
    @State private var wins = 0
    @State private var streak = 0

    var body: some View {
        GameScreen(Game.guess.title) {
            if let w = word {
                let letters = Array(w.w)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        MetaRow(left: "Solved \(wins) · Streak \(streak)", right: "")
                        HStack(spacing: 5) {
                            ForEach(0..<maxMisses, id: \.self) { i in
                                Circle().fill(i < misses ? Theme.line : Theme.coral).frame(width: 11, height: 11)
                            }
                        }
                        .accessibilityElement()
                        .accessibilityLabel("\(maxMisses - misses) wrong guesses left")
                    }
                    Text("Which word means…").foregroundStyle(Theme.muted)
                    Text(w.d).font(.title3)

                    HStack(spacing: 5) {
                        ForEach(letters.indices, id: \.self) { i in
                            let c = letters[i]
                            if guessed.contains(c) {
                                TileView(letter: String(c), maxSize: 42)
                            } else if status == .lost {
                                TileView(letter: String(c), maxSize: 42, face: Theme.coral, ink: .white, base: Theme.coralDeep)
                            } else {
                                ZStack(alignment: .bottom) {
                                    Color.clear
                                    Capsule().fill(Theme.muted).frame(height: 3)
                                }
                                .aspectRatio(1 / 1.12, contentMode: .fit)
                                .frame(maxWidth: 42)
                                .padding(.bottom, 3)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(status == .play ? "\(letters.count) letters" : w.w)

                    switch status {
                    case .play:
                        VStack(spacing: 6) {
                            ForEach(rows, id: \.self) { row in
                                HStack(spacing: 5) {
                                    ForEach(Array(row), id: \.self) { c in
                                        key(c, in: letters)
                                    }
                                }
                            }
                        }
                    case .won, .lost:
                        Text(status == .won
                             ? "Got it. Similar: \(w.s.joined(separator: ", "))."
                             : "Out of guesses. The word was \(w.w).")
                        Button("Next word", action: nextWord).buttonStyle(FilledButton())
                    }
                }
                .card()
            }
        }
        .sensoryFeedback(.error, trigger: misses)
        .sensoryFeedback(.success, trigger: wins)
        .onAppear { if word == nil { nextWord() } }
    }

    private func key(_ c: Character, in letters: [Character]) -> some View {
        let used = guessed.contains(c)
        let hit = used && letters.contains(c)
        return Button { guess(c) } label: {
            Text(String(c).uppercased())
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .frame(maxWidth: 44, minHeight: 48)
                .foregroundStyle(hit ? Color.white : (used ? Theme.muted : Theme.ink))
                .background(hit ? Theme.good : (used ? Theme.line : Theme.option),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(used)
        .accessibilityLabel(String(c))
    }

    private func nextWord() {
        let previous = word?.w
        word = store.pick(1) { $0.w.count <= 10 && $0.w != previous }.first
        guessed = []
        misses = 0
        status = .play
    }

    private func guess(_ c: Character) {
        guard status == .play, let w = word, !guessed.contains(c) else { return }
        guessed.insert(c)
        let letters = Set(w.w)
        if !letters.contains(c) { misses += 1 }
        if letters.isSubset(of: guessed) {
            status = .won
            wins += 1
            streak += 1
            store.record(w.w, correct: misses < maxMisses / 2)
            store.recordBest(.guess, Double(streak))
        } else if misses >= maxMisses {
            status = .lost
            streak = 0
            store.record(w.w, correct: false)
        }
    }
}
