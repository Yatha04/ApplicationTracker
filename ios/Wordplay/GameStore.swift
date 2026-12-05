import Foundation
import Observation

/// Holds the word bank and the player's progress, picks words for games,
/// unlocks levels, downloads new word packs and syncs progress with the word server.
@MainActor
@Observable
final class GameStore {
    /// Share of a level's words that must be mastered to unlock the next level.
    static let unlockShare = 0.7
    /// Mastery (0–5) at which a word counts as mastered.
    static let masteredAt = 4
    /// Grammar questions are quicker to learn, so 2 right answers master one.
    static let grammarMasteredAt = 2

    private(set) var words: [Word] = []
    private(set) var progress = PlayerProgress()
    private(set) var grammar: [GrammarItem] = []
    /// Set when a new level unlocks; the app shows a banner and clears it.
    var levelUp: LevelUp?
    private(set) var syncMessage = "Playing offline"
    private(set) var downloading: Set<Int> = []
    private(set) var downloadingGrammar: Set<Int> = []

    @ObservationIgnored private var bundled: [Word] = []
    @ObservationIgnored private var downloaded: [Word] = []
    @ObservationIgnored private var bundledGrammar: [GrammarItem] = []
    @ObservationIgnored private var downloadedGrammar: [GrammarItem] = []
    @ObservationIgnored private var syncTask: Task<Void, Never>?

    // MARK: Files

    private static var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    private static var progressURL: URL { docs.appendingPathComponent("progress.json") }
    private static var packsURL: URL { docs.appendingPathComponent("downloaded-words.json") }
    private static var grammarPacksURL: URL { docs.appendingPathComponent("downloaded-grammar.json") }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init() {
        if let url = Bundle.main.url(forResource: "words", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([Word].self, from: data) {
            bundled = list
        }
        if let data = try? Data(contentsOf: Self.packsURL),
           let list = try? JSONDecoder().decode([Word].self, from: data) {
            downloaded = list
        }
        if let data = try? Data(contentsOf: Self.progressURL),
           let saved = try? Self.decoder.decode(PlayerProgress.self, from: data) {
            progress = saved
        }
        if let url = Bundle.main.url(forResource: "grammar", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([GrammarItem].self, from: data) {
            bundledGrammar = list
        }
        if let data = try? Data(contentsOf: Self.grammarPacksURL),
           let list = try? JSONDecoder().decode([GrammarItem].self, from: data) {
            downloadedGrammar = list
        }
        rebuildWords()
        rebuildGrammar()
    }

    private func rebuildGrammar() {
        var seen = Set<String>()
        grammar = (bundledGrammar + downloadedGrammar).filter { seen.insert($0.id).inserted }
    }

    private func rebuildWords() {
        var seen = Set<String>()
        words = (bundled + downloaded).filter { seen.insert($0.w.lowercased()).inserted }
    }

    /// Encodes on the main thread (fast) and writes on a background queue, so taps never wait on the disk.
    private let diskQueue = DispatchQueue(label: "wordplay.save", qos: .utility)

    private func save() {
        guard let data = try? Self.encoder.encode(progress) else { return }
        let url = Self.progressURL
        diskQueue.async { try? data.write(to: url, options: .atomic) }
    }

    private func saveDownloaded() {
        if let data = try? JSONEncoder().encode(downloaded) {
            try? data.write(to: Self.packsURL, options: .atomic)
        }
    }

    private func saveDownloadedGrammar() {
        if let data = try? JSONEncoder().encode(downloadedGrammar) {
            try? data.write(to: Self.grammarPacksURL, options: .atomic)
        }
    }

    // MARK: Reading

    var currentLevel: Int { progress.unlockedLevel }
    var available: [Word] { words.filter { $0.level <= progress.unlockedLevel } }
    func mastery(_ w: String) -> Int { progress.mastery[w] ?? 0 }
    var masteredCount: Int { available.filter { mastery($0.w) >= Self.masteredAt }.count }

    func stats(level: Int) -> (mastered: Int, total: Int) {
        let list = words.filter { $0.level == level }
        return (list.filter { mastery($0.w) >= Self.masteredAt }.count, list.count)
    }

    func hasPack(_ level: Int) -> Bool { words.contains { $0.level == level } }

    var hasServer: Bool { serverBase != nil }

    var wordOfTheDay: Word? {
        let list = available.sorted { $0.w < $1.w }
        guard !list.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return list[day % list.count]
    }

    /// One line under the level bar on the home screen.
    var levelHint: String {
        let level = currentLevel
        let s = stats(level: level)
        if s.total == 0 {
            return downloading.contains(level) ? "Getting Level \(level) words…" : "Level \(level) words haven't downloaded yet. Open Settings and tap Sync now."
        }
        let needed = max(0, Int((Double(s.total) * Self.unlockShare).rounded(.up)) - s.mastered)
        if needed > 0 {
            return "Master \(needed) more word\(needed == 1 ? "" : "s") to unlock Level \(level + 1). A word is mastered after about 4 right answers."
        }
        if downloading.contains(level + 1) { return "Unlocking Level \(level + 1): getting new words…" }
        if !hasServer { return "You've finished the built-in levels. Add a word server in Settings to keep getting new words." }
        return "Level \(level + 1) is ready. Couldn't download it yet; it will retry on the next sync."
    }

    func bestText(_ game: Game) -> String? {
        guard let b = progress.best[game.rawValue] else { return nil }
        switch game {
        case .quiz: return "Best \(Int(b))/10"
        case .scramble: return "Best \(Self.format(b))/8"
        case .match: return "Best \(Int(b))s"
        case .guess: return "Best streak \(Int(b))"
        case .cards: return nil
        case .grammar: return "Best \(Int(b))/10"
        }
    }

    static func format(_ x: Double) -> String {
        x.rounded() == x ? String(Int(x)) : String(format: "%.1f", x)
    }

    // MARK: Picking words

    /// Weighted pick: words you know less come up more often, and the current level comes up twice as often.
    func pick(_ n: Int, where include: (Word) -> Bool = { _ in true }) -> [Word] {
        var pool = available.filter(include)
        var out: [Word] = []
        while out.count < n && !pool.isEmpty {
            let weights = pool.map { Double(6 - mastery($0.w)) * ($0.level == currentLevel ? 2 : 1) }
            var r = Double.random(in: 0..<weights.reduce(0, +))
            var i = 0
            while i < pool.count - 1 {
                r -= weights[i]
                if r < 0 { break }
                i += 1
            }
            out.append(pool.remove(at: i))
        }
        return out
    }

    func distractors(_ n: Int, for word: Word) -> [Word] {
        Array(available.filter { $0.w != word.w }.shuffled().prefix(n))
    }

    // MARK: Recording play

    /// Right answers raise a word's mastery by 1; wrong answers drop it by 2 (or 1 when `gentle`).
    func record(_ w: String, correct: Bool, gentle: Bool = false) {
        let m = mastery(w)
        progress.mastery[w] = correct ? min(5, m + 1) : max(0, m - (gentle ? 1 : 2))
        touchStreak()
        changed()
        checkLevel()
    }

    /// Counts today toward the streak without changing any word.
    func markPlayed() {
        touchStreak()
        changed()
    }

    /// Saves a score if it beats the old best. Returns true for a new best.
    @discardableResult
    func recordBest(_ game: Game, _ value: Double) -> Bool {
        let lower = Game.lowerIsBetter.contains(game.rawValue)
        let old = progress.best[game.rawValue]
        let isBest = old.map { lower ? value < $0 : value > $0 } ?? true
        if isBest {
            progress.best[game.rawValue] = value
            changed()
        }
        return isBest
    }

    func resetProgress() {
        progress = PlayerProgress()
        progress.updatedAt = Date()
        save()
        // Overwrite the server copy right away, so the next sync doesn't merge the old progress back in.
        Task { await push() }
    }

    private func touchStreak() {
        let today = Self.dayString(Date())
        guard progress.lastDay != today else { return }
        let yesterday = Self.dayString(Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date())
        progress.streak = progress.lastDay == yesterday ? progress.streak + 1 : 1
        progress.lastDay = today
    }

    static func dayString(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private func changed() {
        progress.updatedAt = Date()
        save()
        scheduleSync()
    }

    // MARK: Levels

    /// Fetches the next level's words early, and unlocks it once enough of this level is mastered.
    private func checkLevel() {
        let level = currentLevel
        let s = stats(level: level)
        guard s.total > 0 else { return }
        let share = Double(s.mastered) / Double(s.total)
        let next = level + 1
        if share >= 0.4 && !hasPack(next) {
            Task { await fetchPack(next) }
        }
        if share >= Self.unlockShare && hasPack(next) {
            progress.unlockedLevel = next
            levelUp = LevelUp(track: .words, level: next)
            changed()
        }
    }

    // MARK: Grammar

    var grammarLevel: Int { progress.grammarLevel }
    var availableGrammar: [GrammarItem] { grammar.filter { $0.level <= progress.grammarLevel } }
    func mastery(_ item: GrammarItem) -> Int { progress.mastery[item.masteryKey] ?? 0 }
    func isMastered(_ item: GrammarItem) -> Bool { mastery(item) >= Self.grammarMasteredAt }
    var grammarMasteredCount: Int { availableGrammar.filter { isMastered($0) }.count }
    func hasGrammarPack(_ level: Int) -> Bool { grammar.contains { $0.level == level } }

    func grammarStats(level: Int) -> (mastered: Int, total: Int) {
        let list = grammar.filter { $0.level == level }
        return (list.filter { isMastered($0) }.count, list.count)
    }

    /// Unlocked topics in the order they're introduced, with how many questions in each are mastered.
    var grammarTopics: [(topic: String, mastered: Int, total: Int, newest: Bool)] {
        var order: [String] = []
        var counts: [String: (Int, Int)] = [:]
        var newest: Set<String> = []
        for item in availableGrammar.sorted(by: { ($0.level, $0.id) < ($1.level, $1.id) }) {
            if counts[item.topic] == nil { order.append(item.topic) }
            let c = counts[item.topic] ?? (0, 0)
            counts[item.topic] = (c.0 + (isMastered(item) ? 1 : 0), c.1 + 1)
            if item.level == grammarLevel { newest.insert(item.topic) }
        }
        return order.map { (topic: $0, mastered: counts[$0]?.0 ?? 0, total: counts[$0]?.1 ?? 0, newest: newest.contains($0)) }
    }

    var ruleOfTheDay: GrammarItem? {
        let list = availableGrammar.sorted { $0.id < $1.id }
        guard !list.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return list[(day * 7) % list.count]
    }

    var grammarHint: String {
        let level = grammarLevel
        let s = grammarStats(level: level)
        if s.total == 0 {
            return downloadingGrammar.contains(level) ? "Getting Grammar level \(level)…" : "Grammar level \(level) hasn't downloaded yet. Open Settings and tap Sync now."
        }
        let needed = max(0, Int((Double(s.total) * Self.unlockShare).rounded(.up)) - s.mastered)
        if needed > 0 {
            return "Master \(needed) more question\(needed == 1 ? "" : "s") to unlock Grammar level \(level + 1). A question is mastered after 2 right answers."
        }
        if downloadingGrammar.contains(level + 1) { return "Unlocking Grammar level \(level + 1): getting new questions…" }
        if !hasServer { return "You've finished the built-in grammar levels. Add a word server in Settings to keep going." }
        return "Grammar level \(level + 1) is ready. Couldn't download it yet; it will retry on the next sync."
    }

    /// Weighted pick: unmastered questions and the current level come up more often. `topic` limits the pick to one topic.
    func pickGrammar(_ n: Int, topic: String? = nil) -> [GrammarItem] {
        var pool = availableGrammar.filter { topic == nil || $0.topic == topic }
        var out: [GrammarItem] = []
        while out.count < n && !pool.isEmpty {
            let weights = pool.map { Double(4 - min(3, mastery($0))) * ($0.level == grammarLevel ? 2 : 1) }
            var r = Double.random(in: 0..<weights.reduce(0, +))
            var i = 0
            while i < pool.count - 1 {
                r -= weights[i]
                if r < 0 { break }
                i += 1
            }
            out.append(pool.remove(at: i))
        }
        return out
    }

    func record(_ item: GrammarItem, correct: Bool) {
        let m = mastery(item)
        progress.mastery[item.masteryKey] = correct ? min(5, m + 1) : max(0, m - 1)
        touchStreak()
        changed()
        checkGrammarLevel()
    }

    private func checkGrammarLevel() {
        let level = grammarLevel
        let s = grammarStats(level: level)
        guard s.total > 0 else { return }
        let share = Double(s.mastered) / Double(s.total)
        let next = level + 1
        if share >= 0.4 && !hasGrammarPack(next) {
            Task { await fetchGrammarPack(next) }
        }
        if share >= Self.unlockShare && hasGrammarPack(next) {
            progress.grammarLevel = next
            levelUp = LevelUp(track: .grammar, level: next)
            changed()
        }
    }

    func fetchGrammarPack(_ level: Int) async {
        guard !hasGrammarPack(level), !downloadingGrammar.contains(level) else { return }
        struct Body: Encodable { let level: Int; let known: [String] }
        guard let body = try? JSONEncoder().encode(Body(level: level, known: grammar.map(\.correctSentence))),
              let r = request("grammar", method: "POST", body: body) else { return }
        downloadingGrammar.insert(level)
        defer { downloadingGrammar.remove(level) }
        do {
            let data = try await send(r)
            let pack = try JSONDecoder().decode(GrammarPack.self, from: data)
            let fresh = pack.items.enumerated().map { n, e in
                GrammarItem(id: "g\(level)-s\(n + 1)", level: level, topic: e.topic, kind: e.kind,
                            prompt: e.prompt, answer: e.answer, wrong: e.wrong, why: e.why)
            }
            guard !fresh.isEmpty else { return }
            downloadedGrammar.append(contentsOf: fresh)
            saveDownloadedGrammar()
            rebuildGrammar()
            syncMessage = "Got \(fresh.count) new grammar questions for level \(level)"
            checkGrammarLevel()
        } catch {
            syncMessage = "Couldn't get Grammar level \(level): \(error.localizedDescription)"
        }
    }

    // MARK: Word server

    private var serverBase: URL? {
        let raw = (UserDefaults.standard.string(forKey: "serverURL") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let url = URL(string: raw), url.scheme == "https" || url.scheme == "http" else { return nil }
        return url
    }

    private func request(_ path: String, method: String = "GET", body: Data? = nil) -> URLRequest? {
        guard let base = serverBase else { return nil }
        var r = URLRequest(url: base.appendingPathComponent(path))
        r.httpMethod = method
        r.timeoutInterval = 120 // generating a new pack can take a while
        let token = UserDefaults.standard.string(forKey: "serverToken") ?? ""
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            r.httpBody = body
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return r
    }

    private enum ServerError: LocalizedError {
        case status(Int, String)
        var errorDescription: String? {
            switch self {
            case .status(401, _): "the access token doesn't match the server's APP_TOKEN"
            case .status(let code, let msg): msg.isEmpty ? "server answered \(code)" : "server answered \(code): \(msg)"
            }
        }
    }

    private func send(_ r: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String ?? ""
            throw ServerError.status(code, msg)
        }
        return data
    }

    func fetchPack(_ level: Int) async {
        guard !hasPack(level), !downloading.contains(level) else { return }
        struct Body: Encodable { let level: Int; let known: [String] }
        guard let body = try? JSONEncoder().encode(Body(level: level, known: words.map(\.w))),
              let r = request("pack", method: "POST", body: body) else { return }
        downloading.insert(level)
        defer { downloading.remove(level) }
        do {
            let data = try await send(r)
            let pack = try JSONDecoder().decode(WordPack.self, from: data)
            let fresh = pack.words.map { Word(w: $0.w.lowercased(), d: $0.d, s: $0.s, level: level) }
            guard !fresh.isEmpty else { return }
            downloaded.append(contentsOf: fresh)
            saveDownloaded()
            rebuildWords()
            syncMessage = "Got \(fresh.count) new words for Level \(level)"
            checkLevel()
        } catch {
            syncMessage = "Couldn't get Level \(level) words: \(error.localizedDescription)"
        }
    }

    /// Pulls progress from the server, merges it with this phone's, restores any missing word packs, then pushes back.
    func syncNow() async {
        guard let r = request("progress") else {
            syncMessage = "Playing offline. Add a word server to sync."
            return
        }
        do {
            let data = try await send(r)
            if let remote = try? Self.decoder.decode(PlayerProgress.self, from: data) {
                let merged = PlayerProgress.merge(progress, remote)
                if merged != progress {
                    progress = merged
                    save()
                }
            }
            for level in 1...(currentLevel + 1) where !hasPack(level) {
                await fetchPack(level)
            }
            for level in 1...(grammarLevel + 1) where !hasGrammarPack(level) {
                await fetchGrammarPack(level)
            }
            checkLevel()
            checkGrammarLevel()
            await push()
        } catch {
            syncMessage = "Sync failed: \(error.localizedDescription)"
        }
    }

    func push() async {
        guard let body = try? Self.encoder.encode(progress),
              let r = request("progress", method: "PUT", body: body) else { return }
        do {
            _ = try await send(r)
            syncMessage = "Synced at \(Date().formatted(date: .omitted, time: .shortened))"
        } catch {
            syncMessage = "Sync failed: \(error.localizedDescription)"
        }
    }

    private func scheduleSync() {
        guard serverBase != nil else { return }
        syncTask?.cancel()
        syncTask = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            await push()
        }
    }
}
