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
                Text("Your Cloudflare Worker's address and the APP_TOKEN you set on it. With a server, new words are generated when you near the end of a level, and progress is backed up. Without one, the 3 built-in levels work fully offline.")
            }

            Section("Progress") {
                LabeledContent("Level", value: "\(store.currentLevel)")
                LabeledContent("Words unlocked", value: "\(store.available.count)")
                LabeledContent("Words mastered", value: "\(store.masteredCount)")
                LabeledContent("Day streak", value: "\(store.progress.streak)")
                Button("Reset progress", role: .destructive) { confirmReset = true }
            }

            Section("How levels work") {
                Text("A right answer adds a dot to a word and a wrong one takes dots away. A word with 4 of 5 dots counts as mastered. Master \(Int(GameStore.unlockShare * 100))% of a level to unlock the next. Games mix in older words you haven't mastered yet.")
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
