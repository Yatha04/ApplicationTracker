import SwiftUI

/// Fifteen cards. Say the meaning to yourself, flip, then mark whether you knew it.
struct FlashcardsView: View {
    @Environment(GameStore.self) private var store

    @State private var deck: [Word] = []
    @State private var index = 0
    @State private var flipped = false
    @State private var known = 0
    @State private var finished = false

    private var current: Word? { deck.indices.contains(index) ? deck[index] : nil }

    var body: some View {
        GameScreen(Game.cards.title) {
            if finished {
                ResultCard(isBest: false,
                           score: "\(known)/\(deck.count)",
                           message: "Cards you marked as still learning will show up more often.",
                           onAgain: start)
            } else if let w = current {
                HStack {
                    Text("Card \(index + 1) of \(deck.count)")
                    Spacer()
                    Text("Known \(known)")
                }
                .font(.subheadline.weight(.semibold))
                .opacity(0.85)

                Button {
                    withAnimation(.spring(duration: 0.35)) { flipped.toggle() }
                } label: {
                    VStack(spacing: 12) {
                        Text(w.w).font(Theme.display(flipped ? 32 : 44)).minimumScaleFactor(0.5).lineLimit(1)
                        if flipped {
                            Text(w.d).font(.title3).multilineTextAlignment(.center)
                            Text("Similar: \(w.s.joined(separator: ", "))").foregroundStyle(Theme.muted)
                            MasteryDots(level: store.mastery(w.w))
                        } else {
                            Text("Say the meaning to yourself, then tap to check").foregroundStyle(Theme.muted)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 260)
                    .card()
                }
                .buttonStyle(.plain)
                .accessibilityHint(flipped ? "" : "Shows the meaning")

                if flipped {
                    HStack(spacing: 10) {
                        Button("Still learning") { move(w, knewIt: false) }.buttonStyle(OutlineButton())
                        Button("I knew it") { move(w, knewIt: true) }.buttonStyle(FilledButton())
                    }
                } else {
                    Button("Reveal") { withAnimation(.spring(duration: 0.35)) { flipped = true } }
                        .buttonStyle(FilledButton())
                }
            }
        }
        .onAppear { if deck.isEmpty { start() } }
    }

    private func start() {
        deck = store.pick(15)
        index = 0
        flipped = false
        known = 0
        finished = false
    }

    private func move(_ w: Word, knewIt: Bool) {
        if knewIt { known += 1 }
        store.record(w.w, correct: knewIt, gentle: true)
        flipped = false
        index += 1
        if index >= deck.count { finished = true }
    }
}
