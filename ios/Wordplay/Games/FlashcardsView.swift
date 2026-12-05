import SwiftUI

/// Fifteen cards. Say the meaning to yourself, tap to flip, then swipe right if you knew it and left if not.
/// The buttons do the same thing for one-handed or accessibility use.
struct FlashcardsView: View {
    @Environment(GameStore.self) private var store

    @State private var deck: [Word] = []
    @State private var index = 0
    @State private var angle = 0.0          // 0 = front, 180 = back
    @State private var drag: CGSize = .zero
    @State private var known = 0
    @State private var finished = false
    @State private var flips = 0
    @State private var committed = 0

    private let threshold: CGFloat = 110
    private var flipped: Bool { angle > 90 }
    private var current: Word? { deck.indices.contains(index) ? deck[index] : nil }
    private var upcoming: Word? { deck.indices.contains(index + 1) ? deck[index + 1] : nil }
    /// -1…1: how far the card has been dragged toward a decision.
    private var lean: Double { Double(max(-1, min(1, drag.width / threshold))) }

    var body: some View {
        GameScreen(Game.cards.title) {
            if finished {
                ResultCard(isBest: false,
                           score: "\(known)/\(deck.count)",
                           message: "Cards you marked as still learning will show up more often.") {
                    Motion.animate { start() }
                }
                .transition(Motion.pop)
            } else if let w = current {
                GameHeader(left: "Card \(index + 1) of \(deck.count)",
                           right: "Known \(known)",
                           value: Double(index) / Double(max(1, deck.count)))

                ZStack {
                    if let next = upcoming {
                        face(front: next)
                            .scaleEffect(0.94 + 0.04 * abs(lean))
                            .offset(y: 14 - 10 * abs(lean))
                            .opacity(0.7 + 0.3 * abs(lean))
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    topCard(w)
                        .id(index)
                        .transition(.asymmetric(insertion: Motion.reduced ? AnyTransition.opacity : AnyTransition.scale(scale: 0.94).combined(with: .opacity),
                                                removal: .identity))
                }
                .padding(.top, 6)

                HStack(spacing: 10) {
                    Button { decide(false) } label: { Label("Still learning", systemImage: "arrow.uturn.left") }
                        .buttonStyle(OutlineButton())
                    Button { decide(true) } label: { Label("I knew it", systemImage: "checkmark") }
                        .buttonStyle(FilledButton(color: Theme.good))
                }
                .opacity(flipped ? 1 : 0.6)

                Text(flipped ? "Swipe right if you knew it, left if not." : "Tap the card to flip it.")
                    .font(.footnote)
                    .opacity(0.8)
                    .frame(maxWidth: .infinity)
                    .contentTransition(.opacity)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: flips)
        .sensoryFeedback(.selection, trigger: abs(lean) >= 1)
        .sensoryFeedback(.success, trigger: committed)
        .onAppear { if deck.isEmpty { start() } }
    }

    // MARK: Card

    private func topCard(_ w: Word) -> some View {
        FlipCard(angle: angle, front: face(front: w), back: face(back: w))
            .overlay(alignment: .top) { stamp }
            .rotationEffect(.degrees(Motion.reduced ? 0 : lean * 8), anchor: .bottom)
            .offset(x: drag.width, y: drag.height * 0.15)
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { drag = $0.translation }
                    .onEnded { value in
                        let predicted = value.predictedEndTranslation.width
                        if abs(value.translation.width) > threshold || abs(predicted) > threshold * 2.2 {
                            decide(value.translation.width > 0)
                        } else {
                            withAnimation(Motion.bouncy) { drag = .zero }
                        }
                    }
            )
            .onTapGesture { flip() }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(flipped ? "" : "Flips the card to show the meaning")
    }

    /// "Knew it" / "Still learning" label that fades in as the card leans.
    private var stamp: some View {
        let knew = lean > 0
        return Text(knew ? "Knew it" : "Still learning")
            .font(.headline.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(knew ? Theme.good : Theme.coral, in: Capsule())
            .rotationEffect(.degrees(knew ? -8 : 8))
            .padding(.top, 18)
            .opacity(abs(lean))
            .accessibilityHidden(true)
    }

    private func face(front w: Word) -> some View {
        VStack(spacing: 14) {
            Text(w.w).font(Theme.display(44)).minimumScaleFactor(0.5).lineLimit(1)
            Text("Say the meaning to yourself, then flip").foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 300)
        .card()
    }

    private func face(back w: Word) -> some View {
        VStack(spacing: 12) {
            Text(w.w).font(Theme.display(30)).minimumScaleFactor(0.5).lineLimit(1)
            Text(w.d).font(.title3.weight(.medium))
            Text("Similar: \(w.s.joined(separator: ", "))").foregroundStyle(Theme.muted)
            MasteryDots(level: store.mastery(w.w))
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 300)
        .card()
    }

    // MARK: Actions

    private func start() {
        deck = store.pick(15)
        index = 0
        angle = 0
        drag = .zero
        known = 0
        finished = false
    }

    private func flip() {
        flips += 1
        if Motion.reduced {
            withAnimation(.easeOut(duration: 0.15)) { angle = flipped ? 0 : 180 }
        } else {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.78)) { angle = flipped ? 0 : 180 }
        }
    }

    /// Throws the card off-screen in the chosen direction, records the answer, then brings in the next card.
    private func decide(_ knewIt: Bool) {
        guard let w = current else { return }
        committed += 1
        if knewIt { known += 1 }
        store.record(w.w, correct: knewIt, gentle: true)

        withAnimation(Motion.reduced ? Animation.easeOut(duration: 0.15) : Animation.easeIn(duration: 0.22)) {
            drag = CGSize(width: knewIt ? 600 : -600, height: drag.height)
        } completion: {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) {
                drag = .zero
                angle = 0
            }
            Motion.animate(Motion.smooth) {
                index += 1
                if index >= deck.count { finished = true }
            }
        }
    }
}

/// A two-sided card that turns around its vertical axis. The face switches exactly at the halfway point.
private struct FlipCard<Front: View, Back: View>: View, Animatable {
    var angle: Double
    let front: Front
    let back: Back

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        ZStack {
            front.opacity(angle < 90 ? 1 : 0)
            back
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(angle < 90 ? 0 : 1)
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
    }
}
