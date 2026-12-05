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
    var grammarLevel = 1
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
        let gLevel = try c.decodeIfPresent(Int.self, forKey: .grammarLevel) ?? 1
        grammarLevel = max(1, gLevel)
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
        r.grammarLevel = max(a.grammarLevel, b.grammarLevel)
        if b.lastDay > a.lastDay || (b.lastDay == a.lastDay && b.streak > a.streak) {
            r.streak = b.streak
            r.lastDay = b.lastDay
        }
        r.updatedAt = max(a.updatedAt, b.updatedAt)
        return r
    }
}

enum Game: String, CaseIterable, Identifiable, Hashable {
    case quiz, scramble, match, guess, cards, grammar
    var id: String { rawValue }

    /// The vocabulary games, in home-screen order (flashcards get their own wide tile).
    static let vocabGrid: [Game] = [.quiz, .scramble, .match, .guess]

    static let lowerIsBetter: Set<String> = [Game.match.rawValue]

    var title: String {
        switch self {
        case .quiz: "Definition quiz"
        case .scramble: "Scramble"
        case .match: "Synonym match"
        case .guess: "Letter by letter"
        case .cards: "Flashcards"
        case .grammar: "Grammar drill"
        }
    }

    var letter: String {
        switch self {
        case .quiz: "Q"
        case .scramble: "S"
        case .match: "M"
        case .guess: "L"
        case .cards: "F"
        case .grammar: "G"
        }
    }

    var blurb: String {
        switch self {
        case .quiz: "Pick the meaning, or the word for a meaning."
        case .scramble: "Rebuild the word from shuffled tiles."
        case .match: "Pair five words with their synonyms."
        case .guess: "Guess the word from its definition."
        case .cards: "Flip, recall, and mark what you know. Words you miss come back more often."
        case .grammar: "Ten questions across every rule you've unlocked, each with a short explanation."
        }
    }
}

/// Words sent by the word server for one level.
struct WordPack: Decodable {
    struct Entry: Decodable { let w: String; let d: String; let s: [String] }
    let level: Int
    let words: [Entry]
}

/// One grammar question. `blank`: the prompt has a ___ to fill. `pick`: choose the correct sentence.
struct GrammarItem: Codable, Hashable, Identifiable {
    let id: String
    let level: Int
    let topic: String
    let kind: String
    let prompt: String
    let answer: String
    let wrong: [String]
    let why: String

    var isBlank: Bool { kind == "blank" }
    /// Key for this item in `PlayerProgress.mastery`, kept apart from vocabulary words.
    var masteryKey: String { "g:" + id }
    /// The finished, correct sentence.
    var correctSentence: String { isBlank ? prompt.replacingOccurrences(of: "___", with: answer) : answer }
}

/// Grammar questions sent by the word server for one level.
struct GrammarPack: Decodable {
    struct Entry: Decodable {
        let topic: String
        let kind: String
        let prompt: String
        let answer: String
        let wrong: [String]
        let why: String
    }
    let level: Int
    let items: [Entry]
}

enum Track: String, Hashable {
    case words, grammar
}

struct LevelUp: Equatable {
    let track: Track
    let level: Int
}
