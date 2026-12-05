import SwiftUI

/// Every unlocked word, grouped by level, searchable by word, meaning or synonym.
struct WordListView: View {
    @Environment(GameStore.self) private var store
    @State private var query = ""

    private var levels: [(level: Int, words: [Word])] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let matches = store.available.filter { w in
            q.isEmpty || w.w.contains(q) || w.d.lowercased().contains(q) || w.s.contains { $0.lowercased().contains(q) }
        }
        return Dictionary(grouping: matches, by: \.level)
            .map { (level: $0.key, words: $0.value.sorted { $0.w < $1.w }) }
            .sorted { $0.level > $1.level }
    }

    var body: some View {
        List {
            if levels.isEmpty {
                Text("No words match.").listRowBackground(Theme.panel)
            }
            ForEach(levels, id: \.level) { group in
                Section {
                    ForEach(group.words) { w in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(w.w).font(.headline.weight(.heavy))
                                Spacer()
                                MasteryDots(level: store.mastery(w.w))
                            }
                            Text(w.d).foregroundStyle(Theme.muted)
                            Text("Similar: \(w.s.joined(separator: ", "))").font(.subheadline).foregroundStyle(Theme.muted)
                        }
                        .foregroundStyle(Theme.ink)
                        .padding(.vertical, 4)
                        .listRowBackground(Theme.panel)
                    }
                } header: {
                    let s = store.stats(level: group.level)
                    Text("Level \(group.level) · \(s.mastered) of \(s.total) mastered")
                        .foregroundStyle(.white)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.board.ignoresSafeArea())
        .searchable(text: $query, prompt: "Search words, meanings, synonyms")
        .navigationTitle("Your words")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.board, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}
