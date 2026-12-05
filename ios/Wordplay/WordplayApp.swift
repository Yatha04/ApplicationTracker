import SwiftUI

@main
struct WordplayApp: App {
    @State private var store = GameStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(store)
                .overlay {
                    if store.levelUp != nil && !Motion.reduced {
                        ConfettiView().ignoresSafeArea()
                    }
                }
                .overlay(alignment: .top) {
                    if let up = store.levelUp {
                        LevelUpBanner(levelUp: up)
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .task {
                                try? await Task.sleep(for: .seconds(3.2))
                                store.levelUp = nil
                            }
                            .onTapGesture { store.levelUp = nil }
                    }
                }
                .animation(.spring(duration: 0.4), value: store.levelUp)
                .sensoryFeedback(.success, trigger: store.levelUp)
                .task { await store.syncNow() }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active: Task { await store.syncNow() }
                    case .background: Task { await store.push() }
                    default: break
                    }
                }
        }
    }
}

private struct LevelUpBanner: View {
    let levelUp: LevelUp
    private var level: Int { levelUp.level }

    var body: some View {
        HStack(spacing: 12) {
            TileView(letter: "\(level)", maxSize: 40).frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(levelUp.track == .words ? "Level \(level) unlocked" : "Grammar level \(level) unlocked")
                    .font(.headline.weight(.heavy))
                Text(levelUp.track == .words ? "New words are mixed into every game." : "New rules are mixed into your grammar drills.")
                    .font(.subheadline).opacity(0.9)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(14)
        .background(Theme.good, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(radius: 8, y: 4)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }
}
