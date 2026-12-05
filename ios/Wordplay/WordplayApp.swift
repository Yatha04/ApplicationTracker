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
                    if let level = store.levelUp {
                        LevelUpBanner(level: level)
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
    let level: Int

    var body: some View {
        HStack(spacing: 12) {
            TileView(letter: "\(level)", maxSize: 40).frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("Level \(level) unlocked").font(.headline.weight(.heavy))
                Text("New words are mixed into every game.").font(.subheadline).opacity(0.9)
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
