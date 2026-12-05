import SwiftUI

enum Route: Hashable {
    case game(Game)
    case words
    case settings
}

struct HomeView: View {
    @Environment(GameStore.self) private var store
    @Namespace private var zoom
    @State private var appeared = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Text("Wordplay").font(Theme.display(32))
                        Spacer()
                        NavigationLink(value: Route.settings) {
                            Image(systemName: "gearshape.fill")
                                .font(.title3)
                                .frame(width: 44, height: 44)
                                .background(Theme.boardDeep, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(PressableStyle(scale: 0.9))
                        .accessibilityLabel("Settings")
                    }

                    if let w = store.wordOfTheDay {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Word of the day").font(.subheadline.weight(.semibold)).opacity(0.85)
                            TileRow(word: w.w, animateIn: true)
                            Text(w.d).font(.title3.weight(.medium))
                            Text("Similar: \(w.s.joined(separator: ", "))").opacity(0.8)
                        }
                    }

                    LevelCard()
                        .entrance(appeared, order: 0)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(Array(Game.allCases.filter { $0 != .cards }.enumerated()), id: \.element) { i, g in
                            gameLink(g).entrance(appeared, order: i + 1)
                        }
                    }
                    gameLink(.cards).entrance(appeared, order: 5)

                    HStack(spacing: 10) {
                        StatBox(value: store.masteredCount, unit: " / \(store.available.count)", label: "words mastered")
                        StatBox(value: store.progress.streak, unit: "", label: "day streak")
                    }
                    .entrance(appeared, order: 6)

                    NavigationLink(value: Route.words) {
                        Text("Browse your \(store.available.count) words")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(.white.opacity(0.35), lineWidth: 2))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle(scale: 0.98))
                }
                .padding(16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .foregroundStyle(.white)
            .tint(.white)
            .background(Theme.board.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .game(let g): destination(g).zoomDestination(g, in: zoom)
                case .words: WordListView()
                case .settings: SettingsView()
                }
            }
            .onAppear { appeared = true }
        }
    }

    private func gameLink(_ g: Game) -> some View {
        NavigationLink(value: Route.game(g)) {
            GameTile(game: g, best: store.bestText(g))
        }
        .buttonStyle(PressableStyle())
        .zoomSource(g, in: zoom)
    }

    @ViewBuilder private func destination(_ g: Game) -> some View {
        switch g {
        case .quiz: QuizView()
        case .scramble: ScrambleView()
        case .match: MatchView()
        case .guess: GuessView()
        case .cards: FlashcardsView()
        }
    }
}

private extension View {
    /// Staggered rise-and-fade the first time the home screen shows.
    func entrance(_ shown: Bool, order: Int) -> some View {
        self
            .opacity(shown ? 1 : 0)
            .offset(y: shown || Motion.reduced ? 0 : 16)
            .animation(Motion.reduced ? Animation.easeOut(duration: 0.2) : Motion.smooth.delay(0.15 + Double(order) * 0.05), value: shown)
    }
}

private struct LevelCard: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        let s = store.stats(level: store.currentLevel)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Level \(store.currentLevel)")
                    .font(Theme.display(24))
                    .contentTransition(.numericText(value: Double(store.currentLevel)))
                Spacer()
                Text("\(s.mastered) / \(s.total) mastered")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.muted)
                    .contentTransition(.numericText(value: Double(s.mastered)))
            }
            ProgressBar(value: s.total == 0 ? 0 : Double(s.mastered) / Double(s.total), marker: GameStore.unlockShare)
            Text(store.levelHint)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .contentTransition(.opacity)
        }
        .animation(Motion.smooth, value: s.mastered)
        .animation(Motion.smooth, value: store.currentLevel)
        .card()
    }
}

private struct GameTile: View {
    let game: Game
    let best: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TileView(letter: game.letter).frame(width: 36)
            Text(game.title).font(.headline.weight(.heavy))
            Text(game.blurb).font(.footnote).foregroundStyle(Theme.muted)
            if let best {
                Text(best).font(.footnote.weight(.semibold)).foregroundStyle(Theme.good)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: game == .cards ? 0 : 150, alignment: .topLeading)
        .multilineTextAlignment(.leading)
        .card()
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private struct StatBox: View {
    let value: Int
    let unit: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("\(value)")
                    .font(Theme.display(28))
                    .contentTransition(.numericText(value: Double(value)))
                Text(unit).font(.headline).opacity(0.7)
            }
            Text(label).font(.subheadline).opacity(0.85)
        }
        .animation(Motion.snappy, value: value)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.boardDeep, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
