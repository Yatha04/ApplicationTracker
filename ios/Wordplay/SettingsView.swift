import SwiftUI

struct SettingsView: View {
    @Environment(GameStore.self) private var store
    @AppStorage("serverURL") private var serverURL = ""
    @AppStorage("serverToken") private var serverToken = ""
    @State private var syncing = false
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section {
                TextField("https://wordplay.yourname.workers.dev", text: $serverURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Access token", text: $serverToken)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    syncing = true
                    Task {
                        await store.syncNow()
                        syncing = false
                    }
                } label: {
                    HStack {
                        Text("Sync now")
                        if syncing { Spacer(); ProgressView() }
                    }
                }
                .disabled(syncing || serverURL.isEmpty)
                Text(store.syncMessage).font(.footnote).foregroundStyle(.secondary)
            } header: {
                Text("Word server")
            } footer: {
                Text("Your Cloudflare Worker's address and the APP_TOKEN you set on it. With a server, new words and grammar questions are generated when you near the end of a level, and progress is backed up. Without one, the 3 built-in levels of each work fully offline.")
            }

            Section("Progress") {
                LabeledContent("Vocabulary level", value: "\(store.currentLevel)")
                LabeledContent("Words mastered", value: "\(store.masteredCount) of \(store.available.count)")
                LabeledContent("Grammar level", value: "\(store.grammarLevel)")
                LabeledContent("Grammar questions mastered", value: "\(store.grammarMasteredCount) of \(store.availableGrammar.count)")
                LabeledContent("Day streak", value: "\(store.progress.streak)")
                Button("Reset progress", role: .destructive) { confirmReset = true }
            }

            Section("How levels work") {
                Text("Vocabulary: a right answer adds a dot to a word and a wrong one takes dots away. A word with 4 of 5 dots counts as mastered. Grammar: a question is mastered after 2 right answers. On both tracks, master \(Int(GameStore.unlockShare * 100))% of a level to unlock the next, and practice mixes in older items you haven't mastered yet.")
                    .font(.subheadline)
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Reset all progress?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset progress", role: .destructive) { store.resetProgress() }
        } message: {
            Text("Word mastery, levels, best scores and your streak go back to the start, here and on the server at the next sync. Downloaded words stay.")
        }
    }
}
