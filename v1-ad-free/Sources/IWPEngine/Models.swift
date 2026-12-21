import Foundation

public enum CardColor: String, Codable, Hashable, Sendable {
    case red = "R"
    case black = "B"

    public init(code: String) {
        self = code.uppercased() == "R" ? .red : .black
    }
}

public struct Card: Hashable, Codable, Sendable {
    public let letter: Character
    public let color: CardColor

    public init(letter: Character, color: CardColor) {
        self.letter = Character(String(letter).uppercased())
        self.color = color
    }

    /// Suit pip shown on the card face (Red = diamond, Black = spade).
    public var displayPip: String { color == .red ? "♦" : "♠" }

    enum CodingKeys: String, CodingKey { case letter, color }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let s = try c.decode(String.self, forKey: .letter)
        self.init(letter: s.first ?? "A", color: try c.decode(CardColor.self, forKey: .color))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(String(letter), forKey: .letter)
        try c.encode(color, forKey: .color)
    }

    /// Index 0...25 for A...Z, or nil for anything else.
    var letterIndex: Int? {
        guard let a = letter.asciiValue, a >= 65, a <= 90 else { return nil }
        return Int(a - 65)
    }
}

public enum UpgradeKey: String, CaseIterable, Codable, Hashable, Sendable {
    case timer, addL, addLen, mulL, mulLen, hands, reroll
    case auto1, auto2, auto3, auto4
    case hint, pot, flushUp, altUp, expL, expN

    public var jsonKey: String { rawValue }

    public var displayName: String {
        switch self {
        case .timer: return "Round Timer"
        case .addL: return "+Pts / Letter"
        case .addLen: return "+Pts / Length"
        case .mulL: return "× Letter Mult"
        case .mulLen: return "× Length Mult"
        case .hands: return "Extra Hand"
        case .reroll: return "Reroll"
        case .auto1: return "Auto 1-Letter"
        case .auto2: return "Auto 2-Letter"
        case .auto3: return "Auto 3-Letter"
        case .auto4: return "Auto 4-Letter"
        case .hint: return "Hints"
        case .pot: return "Pot Bonus"
        case .flushUp: return "Flush Boost"
        case .altUp: return "Alternating Boost"
        case .expL: return "Soft Exp Letter"
        case .expN: return "Soft Exp Length"
        }
    }

    public var category: String {
        switch self {
        case .timer, .hands, .reroll: return "Round"
        case .addL, .addLen, .mulL, .mulLen, .pot: return "Scoring"
        case .auto1, .auto2, .auto3, .auto4: return "Auto"
        case .hint: return "Utility"
        case .flushUp, .altUp: return "Color"
        case .expL, .expN: return "Prestige"
        }
    }

    public var shortEffect: String {
        switch self {
        case .timer: return "+k sec on level k"
        case .addL: return "+1 per letter value"
        case .addLen: return "+1 length bonus / letter"
        case .mulL: return "+0.25× letter part"
        case .mulLen: return "+0.25× length part"
        case .hands: return "+1 hand per round (max 8)"
        case .reroll: return "+1 hand reroll / round"
        case .auto1: return "Auto-score A/I/O per hand"
        case .auto2: return "+1 auto 2-letter word"
        case .auto3: return "+1 auto 3-letter word"
        case .auto4: return "+1 auto 4-letter word"
        case .hint: return "Unlock next hint step"
        case .pot: return "+50% base clear bonus"
        case .flushUp: return "+0.25× Flush multiplier"
        case .altUp: return "+0.15× Alternating mult"
        case .expL: return "+0.05 letter exponent"
        case .expN: return "+0.05 length exponent"
        }
    }
}

public struct UpgradeLevels: Codable, Equatable, Sendable {
    public private(set) var levels: [UpgradeKey: Int]

    public init(_ levels: [UpgradeKey: Int] = [:]) {
        var all = [UpgradeKey: Int]()
        for k in UpgradeKey.allCases { all[k] = levels[k] ?? 0 }
        self.levels = all
    }

    public static func zero() -> UpgradeLevels { UpgradeLevels() }

    public func get(_ key: UpgradeKey) -> Int { levels[key] ?? 0 }

    public func withIncremented(_ key: UpgradeKey) -> UpgradeLevels {
        var next = levels
        next[key] = get(key) + 1
        return UpgradeLevels(next)
    }

    public func with(_ key: UpgradeKey, _ level: Int) -> UpgradeLevels {
        var next = levels
        next[key] = level
        return UpgradeLevels(next)
    }

    // Stored as { "addL": 3, ... } (string keys) so the JSON save is stable and readable.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode([String: Int].self)
        var m = [UpgradeKey: Int]()
        for (k, v) in raw { if let key = UpgradeKey(rawValue: k) { m[key] = max(0, v) } }
        self.init(m)
    }

    public func encode(to encoder: Encoder) throws {
        var raw = [String: Int]()
        for (k, v) in levels { raw[k.jsonKey] = v }
        var c = encoder.singleValueContainer()
        try c.encode(raw)
    }
}

public struct ColorBonusResult: Sendable {
    public let multiplier: Double
    public let isFlush: Bool
    public let isAlternating: Bool
    public let isPair: Bool
    public let tags: [String]
    public let assignedCards: [Card]
}

public struct WordScoreResult: Sendable {
    public let word: String
    public let score: Int64
    public let letterPart: Double
    public let lengthPart: Double
    public let colorBonus: ColorBonusResult
    public let anteMultiplier: Double
    public let prestigeMultiplier: Double
    public let extraMultiplier: Double
}

public struct FoundWordEntry: Hashable, Sendable {
    public let word: String
    public let score: Int64
    public let tags: [String]
    public let assignedColors: [CardColor]
    public let isAuto: Bool
}

public struct HintItem: Hashable, Sendable {
    public let targetLength: Int
    public let pattern: String
    public let isFallback: Bool
}

public struct HandState: Sendable {
    public let slotIndex: Int
    public let cards: [Card]
    public let validWords: Set<String>
    public var foundWords: [FoundWordEntry]
    public var handPoints: Int64
    public var clearsInSlot: Int
    public var lastClearBanner: String?
    /// Monotonic id so UI can animate a fresh deal.
    public var dealID: Int

    public init(slotIndex: Int, cards: [Card], validWords: Set<String>,
                foundWords: [FoundWordEntry] = [], handPoints: Int64 = 0,
                clearsInSlot: Int = 0, lastClearBanner: String? = nil, dealID: Int = 0) {
        self.slotIndex = slotIndex
        self.cards = cards
        self.validWords = validWords
        self.foundWords = foundWords
        self.handPoints = handPoints
        self.clearsInSlot = clearsInSlot
        self.lastClearBanner = lastClearBanner
        self.dealID = dealID
    }

    public var foundWordSet: Set<String> { Set(foundWords.map { $0.word }) }
    public var remainingCount: Int { max(0, validWords.count - foundWords.count) }
    public var isCleared: Bool { !validWords.isEmpty && foundWords.count >= validWords.count }
    public var isNearClear: Bool { !validWords.isEmpty && (1...2).contains(remainingCount) && !foundWords.isEmpty }
}

public enum SubmitWordOutcome: Sendable {
    case accepted(entry: FoundWordEntry, handCleared: Bool, clearBonus: Int64,
                  newAnte: Int?, autoEntriesAfterRedeal: [FoundWordEntry])
    case rejected(reason: String)
}

public struct RoundSummary: Sendable, Equatable {
    public let roundNumber: Int
    public let roundPoints: Int64
    public let wordsFound: Int
    public let autoWordsFound: Int
    public let handsCleared: Int
    public let clearBonusTotal: Int64
    public let anteReached: Int
    public let anteAdvanced: Bool
}

public struct SaveState: Codable, Equatable, Sendable {
    public var points: Int64 = 0
    public var lifetimePointsThisRun: Int64 = 0
    public var totalLifetimePoints: Int64 = 0
    public var ante: Int = 1
    public var roundNumber: Int = 1
    public var prestigeChips: Int64 = 0
    public var prestigeCount: Int = 0
    public var bestRoundPoints: Int64 = 0
    public var totalWordsFound: Int64 = 0
    public var totalHandsCleared: Int64 = 0
    public var upgrades: UpgradeLevels = .zero()

    public init() {}

    enum CodingKeys: String, CodingKey {
        case points, lifetimePointsThisRun, totalLifetimePoints, ante, roundNumber, prestigeChips,
             prestigeCount, bestRoundPoints, totalWordsFound, totalHandsCleared, upgrades
    }

    // Tolerant decoding: any missing field falls back to its default so old saves keep loading.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        points = try c.decodeIfPresent(Int64.self, forKey: .points) ?? 0
        lifetimePointsThisRun = try c.decodeIfPresent(Int64.self, forKey: .lifetimePointsThisRun) ?? 0
        totalLifetimePoints = try c.decodeIfPresent(Int64.self, forKey: .totalLifetimePoints) ?? 0
        ante = max(1, try c.decodeIfPresent(Int.self, forKey: .ante) ?? 1)
        roundNumber = max(1, try c.decodeIfPresent(Int.self, forKey: .roundNumber) ?? 1)
        prestigeChips = try c.decodeIfPresent(Int64.self, forKey: .prestigeChips) ?? 0
        prestigeCount = try c.decodeIfPresent(Int.self, forKey: .prestigeCount) ?? 0
        bestRoundPoints = try c.decodeIfPresent(Int64.self, forKey: .bestRoundPoints) ?? 0
        totalWordsFound = try c.decodeIfPresent(Int64.self, forKey: .totalWordsFound) ?? 0
        totalHandsCleared = try c.decodeIfPresent(Int64.self, forKey: .totalHandsCleared) ?? 0
        upgrades = try c.decodeIfPresent(UpgradeLevels.self, forKey: .upgrades) ?? .zero()
    }
}
