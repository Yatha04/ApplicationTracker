import Foundation

/// One vocabulary word. `level` is the tier it belongs to (1–3 ship with the app, 4+ come from the word server).
struct Word: Codable, Hashable, Identifiable {
    let w: String
    let d: String
    let s: [String]
    let level: Int
    var id: String { w }
}

/// Everything the player has earned. Saved on the phone and, if a word server is set up, synced to it.
struct PlayerProgress: Codable, Equatable {
    var mastery: [String: Int] = [:]   // word -> 0...5
    var best: [String: Double] = [:]   // game id -> best score
    var streak = 0
    var lastDay = ""                   // yyyy-MM-dd, local time
    var unlockedLevel = 1
    var updatedAt = Date(timeIntervalSince1970: 0)

    init() {}

    // Tolerant decoding so older or partial saves still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mastery = try c.decodeIfPresent([String: Int].self, forKey: .mastery) ?? [:]
        best = try c.decodeIfPresent([String: Double].self, forKey: .best) ?? [:]
        streak = try c.decodeIfPresent(Int.self, forKey: .streak) ?? 0
        lastDay = try c.decodeIfPresent(String.self, forKey: .lastDay) ?? ""
        let level = try c.decodeIfPresent(Int.self, forKey: .unlockedLevel) ?? 1
        unlockedLevel = max(1, level)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date(timeIntervalSince1970: 0)
    }

    /// Combines two copies (this phone and the server) without losing anything either one earned.
    static func merge(_ a: PlayerProgress, _ b: PlayerProgress) -> PlayerProgress {
        var r = a
        for (k, v) in b.mastery { r.mastery[k] = max(r.mastery[k] ?? 0, v) }
        for (k, v) in b.best {
            if let cur = r.best[k] {
                r.best[k] = Game.lowerIsBetter.contains(k) ? min(cur, v) : max(cur, v)
            } else {
                r.best[k] = v
            }
        }
        r.unlockedLevel = max(a.unlockedLevel, b.unlockedLevel)
        if b.lastDay > a.lastDay || (b.lastDay == a.lastDay && b.streak > a.streak) {
            r.streak = b.streak
            r.lastDay = b.lastDay
        }
        r.updatedAt = max(a.updatedAt, b.updatedAt)
        return r
    }
}

enum Game: String, CaseIterable, Identifiable, Hashable {
    case quiz, scramble, match, guess, cards
    var id: String { rawValue }

    static let lowerIsBetter: Set<String> = [Game.match.rawValue]

    var title: String {
        switch self {
        case .quiz: "Definition quiz"
        case .scramble: "Scramble"
        case .match: "Synonym match"
        case .guess: "Letter by letter"
        case .cards: "Flashcards"
        }
    }

    var letter: String {
        switch self {
        case .quiz: "Q"
        case .scramble: "S"
        case .match: "M"
        case .guess: "L"
        case .cards: "F"
        }
    }

    var blurb: String {
        switch self {
        case .quiz: "Pick the meaning, or the word for a meaning."
        case .scramble: "Rebuild the word from shuffled tiles."
        case .match: "Pair five words with their synonyms."
        case .guess: "Guess the word from its definition."
        case .cards: "Flip, recall, and mark what you know. Words you miss come back more often."
        }
    }
}

/// Words sent by the word server for one level.
struct WordPack: Decodable {
    struct Entry: Decodable { let w: String; let d: String; let s: [String] }
    let level: Int
    let words: [Entry]
}
