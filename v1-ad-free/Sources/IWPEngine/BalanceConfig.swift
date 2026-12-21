import Foundation

/// Mirrors /balance.json (version "0.2-proposed"). Unknown keys (e.g. the v2 app's "ads" block) are ignored.
public struct BalanceConfig: Decodable, Sendable {
    public struct Deck: Decodable, Sendable {
        public let letters: String
        public let copiesPerLetter: Int
        public let colors: [String]
        public let size: Int
        public let letterWeights: [String: Int]
    }
    public struct Deal: Decodable, Sendable {
        public let handSize: Int
        public let minVowels: Int
        public let vowels: String
        public let redealIfBelowMinVowels: Bool
        public let maxRedeals: Int
        public let maxVowels: Int?
    }
    public struct Round: Decodable, Sendable {
        public let baseTimerSec: Int
        public let anteBonusSecPerAnte: Int
        public let startHands: Int
        public let maxHands: Int
    }
    public struct DictionaryConfig: Decodable, Sendable {
        public let file: String
        public let extraOneLetterWords: [String]
        public let minWordLength: Int
    }
    public struct Scoring: Decodable, Sendable {
        public let addPerLetterPerLevel: Double
        public let addPerLengthPerLevel: Double
        public let multPerLetterPerLevel: Double
        public let multPerLengthPerLevel: Double
        public let softExponentStep: Double
        public let softExponentCap: Double
        public let exponentialMode: String
        public let roundDownFinalWordScore: Bool
    }
    public struct Bonus: Decodable, Sendable {
        public let base: Double
        public let perUpgradeLevel: Double
        public let maxUpgradeLevel: Int
    }
    public struct PairBonus: Decodable, Sendable {
        public let base: Double
        public let stacksWithFlushOrAlternating: Bool
    }
    public struct ColorBonuses: Decodable, Sendable {
        public let minLengthForFlushOrAlternating: Int
        public let flush: Bonus
        public let alternating: Bonus
        public let pair: PairBonus
    }
    public struct ClearBonus: Decodable, Sendable {
        public let fractionOfHandPoints: Double
        public let potUpgradeBonusPerLevel: Double
    }
    public struct Antes: Decodable, Sendable {
        public let cumulativeTargets: [Int64]
        public let scoreMultiplier: [Double]
    }
    public struct Prestige: Decodable, Sendable {
        public let unlockAfterAnte: Int
        public let bonusPerChip: Double
        public let unlocksExponential: Bool
    }
    public struct HintStep: Decodable, Sendable {
        public let level: Int
        public let wordLength: Int
        public let letterIndex: Int
    }
    public struct Hints: Decodable, Sendable {
        public let steps: [HintStep]
        public let speedBonusPerLevel: [Double]
    }
    public struct UpgradeSpec: Decodable, Sendable {
        public let costBase: Double?
        public let costGrowth: Double?
        public let costs: [Int64]?
        public let maxLevel: Int
        public let unlockAnte: Int
        public let unlockAfterPrestige: Int

        enum CodingKeys: String, CodingKey {
            case costBase, costGrowth, costs, maxLevel, unlockAnte, unlockAfterPrestige
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            costBase = try c.decodeIfPresent(Double.self, forKey: .costBase)
            costGrowth = try c.decodeIfPresent(Double.self, forKey: .costGrowth)
            costs = try c.decodeIfPresent([Int64].self, forKey: .costs)
            maxLevel = try c.decode(Int.self, forKey: .maxLevel)
            unlockAnte = try c.decodeIfPresent(Int.self, forKey: .unlockAnte) ?? 1
            unlockAfterPrestige = try c.decodeIfPresent(Int.self, forKey: .unlockAfterPrestige) ?? 0
        }
    }

    public let version: String
    public let deck: Deck
    public let deal: Deal
    public let round: Round
    public let dictionary: DictionaryConfig
    public let letterValues: [String: Int]
    public let lengthBonusPerLetter: [String: Int]
    public let scoring: Scoring
    public let colorBonuses: ColorBonuses
    public let clearBonus: ClearBonus
    public let antes: Antes
    public let prestige: Prestige
    public let hints: Hints
    public let upgradeSpecs: [String: UpgradeSpec]

    enum CodingKeys: String, CodingKey {
        case version, deck, deal, round, dictionary, letterValues, lengthBonusPerLetter, scoring,
             colorBonuses, clearBonus, antes, prestige, hints, upgrades
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(String.self, forKey: .version)
        deck = try c.decode(Deck.self, forKey: .deck)
        deal = try c.decode(Deal.self, forKey: .deal)
        round = try c.decode(Round.self, forKey: .round)
        dictionary = try c.decode(DictionaryConfig.self, forKey: .dictionary)
        letterValues = try c.decode([String: Int].self, forKey: .letterValues)
        lengthBonusPerLetter = try c.decode([String: Int].self, forKey: .lengthBonusPerLetter)
        scoring = try c.decode(Scoring.self, forKey: .scoring)
        colorBonuses = try c.decode(ColorBonuses.self, forKey: .colorBonuses)
        clearBonus = try c.decode(ClearBonus.self, forKey: .clearBonus)
        antes = try c.decode(Antes.self, forKey: .antes)
        prestige = try c.decode(Prestige.self, forKey: .prestige)
        hints = try c.decode(Hints.self, forKey: .hints)
        upgradeSpecs = try c.decode([String: UpgradeSpec].self, forKey: .upgrades)
    }

    public static func parse(data: Data) throws -> BalanceConfig {
        try JSONDecoder().decode(BalanceConfig.self, from: data)
    }

    public static func load(url: URL) throws -> BalanceConfig {
        try parse(data: Data(contentsOf: url))
    }

    public func spec(_ key: UpgradeKey) -> UpgradeSpec? { upgradeSpecs[key.jsonKey] }

    public func letterValue(_ ch: Character) -> Int { letterValues[String(ch)] ?? 0 }

    public func anteMultiplier(_ ante: Int) -> Double {
        let idx = min(max(ante - 1, 0), antes.scoreMultiplier.count - 1)
        return antes.scoreMultiplier[idx]
    }

    /// Cumulative lifetime-points target to reach the next ante, or nil at the top of the ladder.
    public func nextAnteTarget(_ ante: Int) -> Int64? {
        let idx = ante - 1
        return antes.cumulativeTargets.indices.contains(idx) ? antes.cumulativeTargets[idx] : nil
    }
}
