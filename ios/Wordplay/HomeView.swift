import SwiftUI

enum Route: Hashable {
    case game(Game)
    case words
    case settings
}

struct HomeView: View {
    @Environment(GameStore.self) private var store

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
                        .accessibilityLabel("Settings")
                    }

                    if let w = store.wordOfTheDay {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Word of the day").font(.subheadline.weight(.semibold)).opacity(0.85)
                            TileRow(word: w.w)
                            Text(w.d).font(.title3)
                            Text("Similar: \(w.s.joined(separator: ", "))").opacity(0.8)
                        }
                    }

                    LevelCard()

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(Game.allCases.filter { $0 != .cards }) { g in
                            NavigationLink(value: Route.game(g)) { GameTile(game: g, best: store.bestText(g)) }
                                .buttonStyle(.plain)
                        }
                    }
                    NavigationLink(value: Route.game(.cards)) { GameTile(game: .cards, best: nil) }
                        .buttonStyle(.plain)

                    HStack(spacing: 10) {
                        StatBox(value: "\(store.masteredCount)", unit: " / \(store.available.count)", label: "words mastered")
                        StatBox(value: "\(store.progress.streak)", unit: "", label: "day streak")
                    }

                    NavigationLink(value: Route.words) {
                        Text("Browse your \(store.available.count) words")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(.white.opacity(0.35), lineWidth: 2))
                    }
                }
                .padding(16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .foregroundStyle(.white)
            .tint(.white)
            .background(Theme.board.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .game(let g): destination(g)
                case .words: WordListView()
                case .settings: SettingsView()
                }
            }
        }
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

private struct LevelCard: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        let s = store.stats(level: store.currentLevel)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Level \(store.currentLevel)").font(Theme.display(24))
                Spacer()
                Text("\(s.mastered) / \(s.total) mastered")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.muted)
            }
            ProgressBar(value: s.total == 0 ? 0 : Double(s.mastered) / Double(s.total), marker: GameStore.unlockShare)
            Text(store.levelHint).font(.subheadline).foregroundStyle(Theme.muted)
        }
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
        .card()
    }
}

private struct StatBox: View {
    let value: String
    let unit: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            (Text(value).font(Theme.display(28)) + Text(unit).font(.headline).foregroundColor(.white.opacity(0.7)))
            Text(label).font(.subheadline).opacity(0.85)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.boardDeep, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
