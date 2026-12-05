import SwiftUI

enum Route: Hashable {
    case game(Game)
    case grammarDrill(String?)
    case grammarTopics
    case words
    case settings
}

struct HomeView: View {
    @Environment(GameStore.self) private var store
    @AppStorage("track") private var track = Track.words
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

                    TrackPicker(track: $track)

                    Group {
                        switch track {
                        case .words: vocabulary
                        case .grammar: grammarSection
                        }
                    }
                    .id(track)
                    .transition(Motion.reduced ? AnyTransition.opacity : AnyTransition.asymmetric(
                        insertion: .move(edge: track == .grammar ? .trailing : .leading).combined(with: .opacity),
                        removal: .opacity))

                    HStack(spacing: 10) {
                        if track == .words {
                            StatBox(value: store.masteredCount, unit: " / \(store.available.count)", label: "words mastered")
                        } else {
                            StatBox(value: store.grammarMasteredCount, unit: " / \(store.availableGrammar.count)", label: "questions mastered")
                        }
                        StatBox(value: store.progress.streak, unit: "", label: "day streak")
                    }
                    .entrance(appeared, order: 6)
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
                case .grammarDrill(let topic): GrammarDrillView(topic: topic)
                case .grammarTopics: GrammarTopicsView().zoomDestination("topics", in: zoom)
                case .words: WordListView()
                case .settings: SettingsView()
                }
            }
            .onAppear { appeared = true }
        }
    }

    // MARK: Tracks

    @ViewBuilder private var vocabulary: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let w = store.wordOfTheDay {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Word of the day").font(.subheadline.weight(.semibold)).opacity(0.85)
                    TileRow(word: w.w, animateIn: true)
                    Text(w.d).font(.title3.weight(.medium))
                    Text("Similar: \(w.s.joined(separator: ", "))").opacity(0.8)
                }
            }

            let s = store.stats(level: store.currentLevel)
            LevelCard(title: "Level \(store.currentLevel)", level: store.currentLevel,
                      mastered: s.mastered, total: s.total, hint: store.levelHint)
                .entrance(appeared, order: 0)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(Array(Game.vocabGrid.enumerated()), id: \.element) { i, g in
                    gameLink(g).entrance(appeared, order: i + 1)
                }
            }
            gameLink(.cards).entrance(appeared, order: 5)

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
    }

    @ViewBuilder private var grammarSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let rule = store.ruleOfTheDay {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Rule of the day · \(rule.topic)").font(.subheadline.weight(.semibold)).opacity(0.85)
                    Text(rule.correctSentence).font(Theme.display(24))
                    Text(rule.why).opacity(0.85)
                }
            }

            let s = store.grammarStats(level: store.grammarLevel)
            LevelCard(title: "Grammar level \(store.grammarLevel)", level: store.grammarLevel,
                      mastered: s.mastered, total: s.total, hint: store.grammarHint)
                .entrance(appeared, order: 0)

            gameLink(.grammar).entrance(appeared, order: 1)

            NavigationLink(value: Route.grammarTopics) {
                HStack(alignment: .center, spacing: 14) {
                    TileView(letter: "T").frame(width: 36)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Practice by topic").font(.headline.weight(.heavy))
                        Text("\(store.grammarTopics.count) topics unlocked. Drill the ones that trip you up.")
                            .font(.footnote).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                .card()
            }
            .buttonStyle(PressableStyle())
            .zoomSource("topics", in: zoom)
            .entrance(appeared, order: 2)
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
        case .grammar: GrammarDrillView(topic: nil)
        }
    }
}

/// Two-option switch whose highlight slides between options.
private struct TrackPicker: View {
    @Binding var track: Track
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 4) {
            option(.words, "Vocabulary")
            option(.grammar, "Grammar")
        }
        .padding(4)
        .background(Theme.boardDeep, in: Capsule())
        .sensoryFeedback(.selection, trigger: track)
    }

    private func option(_ t: Track, _ label: String) -> some View {
        Button {
            Motion.animate(Motion.snappy) { track = t }
        } label: {
            Text(label)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(track == t ? Theme.tileInk : .white.opacity(0.8))
                .frame(maxWidth: .infinity, minHeight: 40)
                .background {
                    if track == t {
                        Capsule().fill(Theme.tile).matchedGeometryEffect(id: "pill", in: pill)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(track == t ? .isSelected : [])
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
    let title: String
    let level: Int
    let mastered: Int
    let total: Int
    let hint: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(Theme.display(24))
                    .contentTransition(.numericText(value: Double(level)))
                Spacer()
                Text("\(mastered) / \(total) mastered")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.muted)
                    .contentTransition(.numericText(value: Double(mastered)))
            }
            ProgressBar(value: total == 0 ? 0 : Double(mastered) / Double(total), marker: GameStore.unlockShare)
            Text(hint)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .contentTransition(.opacity)
        }
        .animation(Motion.smooth, value: mastered)
        .animation(Motion.smooth, value: level)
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
        .frame(maxWidth: .infinity, minHeight: Game.vocabGrid.contains(game) ? 150 : 0, alignment: .topLeading)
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
