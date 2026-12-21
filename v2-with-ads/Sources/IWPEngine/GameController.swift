import Foundation

public final class GameController {
    public let config: BalanceConfig
    public let dictionary: WordDictionary
    public let dealer: DeckAndDealer
    public let scoring: ScoringEngine
    public let hintEngine: HintEngine

    public private(set) var state = SaveState()
    public private(set) var isRoundActive = false
    public private(set) var hands: [HandState] = []
    public private(set) var activeHandIndex = 0
    public private(set) var rerollsRemaining = 0
    public private(set) var roundRemainingMs: Int64 = 0
    public private(set) var roundTotalMs: Int64 = 30_000

    public private(set) var roundPoints: Int64 = 0
    public private(set) var roundWordsFound = 0
    public private(set) var roundAutoWordsFound = 0
    public private(set) var roundHandsCleared = 0
    public private(set) var roundClearBonusTotal: Int64 = 0
    private var roundStartAnte = 1
    private var dealCounter = 0

    /// External score multiplier hook applied to every word score (1.0 = none).
    /// The ad-free game never changes it; the v2 build drives it from the rewarded Score Boost.
    public var scoreMultiplier: Double = 1.0

    public init(config: BalanceConfig, dictionary: WordDictionary,
                rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.config = config
        self.dictionary = dictionary
        self.dealer = DeckAndDealer(config: config, rng: rng)
        self.scoring = ScoringEngine(config: config)
        self.hintEngine = HintEngine(config: config)
    }

    public func activeHand() -> HandState? { hands.indices.contains(activeHandIndex) ? hands[activeHandIndex] : nil }

    // MARK: Save / reset

    public func loadSave(_ saved: SaveState) {
        var s = saved
        s.ante = max(scoring.anteForLifetimePoints(saved.lifetimePointsThisRun), saved.ante)
        state = s
        isRoundActive = false
        hands.removeAll()
        activeHandIndex = 0
    }

    public func resetSave() {
        state = SaveState()
        isRoundActive = false
        hands.removeAll()
        activeHandIndex = 0
        rerollsRemaining = 0
        roundPoints = 0
    }

    // MARK: Round lifecycle

    @discardableResult
    public func startRound() -> [FoundWordEntry] {
        let numHands = scoring.handsCount(upgrades: state.upgrades)
        let timerSec = scoring.timerSeconds(upgrades: state.upgrades, ante: state.ante)
        roundTotalMs = Int64(timerSec) * 1000
        roundRemainingMs = roundTotalMs
        rerollsRemaining = state.upgrades.get(.reroll)
        roundPoints = 0
        roundWordsFound = 0
        roundAutoWordsFound = 0
        roundHandsCleared = 0
        roundClearBonusTotal = 0
        roundStartAnte = state.ante
        isRoundActive = true

        hands.removeAll()
        var allAuto = [FoundWordEntry]()
        for slot in 0..<numHands {
            let (hand, auto) = dealAndApplyAutoWords(slot: slot, clearsSoFar: 0)
            hands.append(hand)
            allAuto.append(contentsOf: auto)
        }
        activeHandIndex = 0
        return allAuto
    }

    public func selectHand(_ index: Int) {
        if hands.indices.contains(index) { activeHandIndex = index }
    }

    /// Advances the round clock. Returns the summary when time runs out.
    public func tickTimer(elapsedMs: Int64) -> RoundSummary? {
        if !isRoundActive { return nil }
        roundRemainingMs = max(0, roundRemainingMs - elapsedMs)
        return roundRemainingMs <= 0 ? finishRound() : nil
    }

    @discardableResult
    public func finishRound() -> RoundSummary {
        let summary = RoundSummary(
            roundNumber: state.roundNumber, roundPoints: roundPoints, wordsFound: roundWordsFound,
            autoWordsFound: roundAutoWordsFound, handsCleared: roundHandsCleared,
            clearBonusTotal: roundClearBonusTotal, anteReached: state.ante,
            anteAdvanced: state.ante > roundStartAnte)
        isRoundActive = false
        hands.removeAll()
        activeHandIndex = 0
        state.roundNumber += 1
        state.bestRoundPoints = max(state.bestRoundPoints, roundPoints)
        return summary
    }

    @discardableResult
    public func rerollHand(_ slot: Int) -> [FoundWordEntry]? {
        guard isRoundActive, rerollsRemaining > 0, hands.indices.contains(slot) else { return nil }
        rerollsRemaining -= 1
        let clears = hands[slot].clearsInSlot
        let (newHand, auto) = dealAndApplyAutoWords(slot: slot, clearsSoFar: clears)
        hands[slot] = newHand
        activeHandIndex = slot
        return auto
    }

    @discardableResult
    public func rerollActiveHand() -> [FoundWordEntry]? { rerollHand(activeHandIndex) }

    // MARK: Words

    public func submitWord(_ rawWord: String, handIndex: Int? = nil) -> SubmitWordOutcome {
        guard isRoundActive else { return .rejected(reason: "Start a round first") }
        let idx = handIndex ?? activeHandIndex
        guard hands.indices.contains(idx) else { return .rejected(reason: "No active hand") }
        activeHandIndex = idx
        let hand = hands[idx]
        let word = rawWord.trimmingCharacters(in: .whitespaces).uppercased()
        if word.isEmpty { return .rejected(reason: "Tap cards to build a word") }
        if !scoring.canFormWord(word, hand: hand.cards) { return .rejected(reason: "Letters not in Hand \(idx + 1)") }
        if !hand.validWords.contains(word) { return .rejected(reason: "'\(word)' not in dictionary") }
        if hand.foundWords.contains(where: { $0.word == word }) { return .rejected(reason: "'\(word)' already found") }

        let res = scoring.scoreWord(word, hand: hand.cards, upgrades: state.upgrades, ante: state.ante,
                                    prestigeChips: state.prestigeChips, extraMultiplier: scoreMultiplier)
        let entry = FoundWordEntry(word: word, score: res.score, tags: res.colorBonus.tags,
                                   assignedColors: res.colorBonus.assignedCards.map { $0.color }, isAuto: false)
        hands[idx].foundWords.insert(entry, at: 0)
        hands[idx].handPoints += entry.score
        hands[idx].lastClearBanner = nil
        roundWordsFound += 1
        let anteBefore = state.ante
        bankPoints(entry.score, countAsWord: true, countAsClear: false)

        var cleared = false
        var clearBonusAmount: Int64 = 0
        var autoAfter = [FoundWordEntry]()

        if hands[idx].isCleared {
            cleared = true
            clearBonusAmount = scoring.clearBonus(handPoints: hands[idx].handPoints, upgrades: state.upgrades)
            bankPoints(clearBonusAmount, countAsWord: false, countAsClear: true)
            roundHandsCleared += 1
            roundClearBonusTotal += clearBonusAmount
            var (fresh, auto) = dealAndApplyAutoWords(slot: hands[idx].slotIndex, clearsSoFar: hands[idx].clearsInSlot + 1)
            fresh.lastClearBanner = "★ CLEARED +\(NumberFormat.fmt(clearBonusAmount)) POT → NEW HAND"
            hands[idx] = fresh
            autoAfter = auto
        }

        return .accepted(entry: entry, handCleared: cleared, clearBonus: clearBonusAmount,
                         newAnte: state.ante > anteBefore ? state.ante : nil, autoEntriesAfterRedeal: autoAfter)
    }

    public func hints(for slot: Int? = nil) -> [HintItem] {
        let i = slot ?? activeHandIndex
        guard hands.indices.contains(i) else { return [] }
        return hintEngine.hints(for: hands[i], hintLevel: state.upgrades.get(.hint))
    }

    // MARK: Upgrades & prestige

    public func canBuyUpgrade(_ key: UpgradeKey) -> Bool {
        guard let spec = config.spec(key) else { return false }
        let lvl = state.upgrades.get(key)
        if lvl >= spec.maxLevel { return false }
        if !scoring.isUpgradeUnlocked(key, ante: state.ante, prestigeCount: state.prestigeCount) { return false }
        guard let cost = scoring.upgradeCost(key, level: lvl) else { return false }
        return state.points >= cost
    }

    public func affordableUpgradeCount() -> Int { UpgradeKey.allCases.filter { canBuyUpgrade($0) }.count }

    @discardableResult
    public func buyUpgrade(_ key: UpgradeKey) -> Bool {
        guard canBuyUpgrade(key), let cost = scoring.upgradeCost(key, level: state.upgrades.get(key)) else { return false }
        state.points -= cost
        state.upgrades = state.upgrades.withIncremented(key)
        return true
    }

    public func canPrestigeNow() -> Bool {
        scoring.canPrestige(ante: state.ante, lifetimePointsThisRun: state.lifetimePointsThisRun)
    }

    public func pendingPrestigeChips() -> Int64 { scoring.prestigeChipsForRun(state.lifetimePointsThisRun) }

    /// Cash out: resets points, upgrades, ante and round number; keeps chips, prestige count and lifetime records.
    @discardableResult
    public func performPrestige() -> Int64 {
        guard canPrestigeNow() else { return 0 }
        let earned = pendingPrestigeChips()
        isRoundActive = false
        hands.removeAll()
        activeHandIndex = 0
        var next = SaveState()
        next.totalLifetimePoints = state.totalLifetimePoints
        next.prestigeChips = state.prestigeChips + earned
        next.prestigeCount = state.prestigeCount + 1
        next.bestRoundPoints = state.bestRoundPoints
        next.totalWordsFound = state.totalWordsFound
        next.totalHandsCleared = state.totalHandsCleared
        state = next
        return earned
    }

    // MARK: External bonus hooks (inert in the ad-free build)

    /// Adds bonus points to the bank (counts toward round, lifetime and ante progress).
    public func grantBonusPoints(_ amount: Int64) {
        if amount > 0 { bankPoints(amount, countAsWord: false, countAsClear: false) }
    }

    /// Adds extra hand rerolls for the current round.
    public func grantExtraRerolls(_ count: Int) {
        if isRoundActive && count > 0 { rerollsRemaining += count }
    }

    // MARK: Internals

    private func dealAndApplyAutoWords(slot: Int, clearsSoFar: Int, depth: Int = 0) -> (HandState, [FoundWordEntry]) {
        var cards = dealer.dealHand()
        var valid = dictionary.solveHand(cards)
        var attempts = 0
        while valid.isEmpty && attempts < 10 { // vanishingly rare; never leave a hand with nothing to find
            cards = dealer.dealHand()
            valid = dictionary.solveHand(cards)
            attempts += 1
        }
        dealCounter += 1
        var hand = HandState(slotIndex: slot, cards: cards, validWords: valid,
                             clearsInSlot: clearsSoFar, dealID: dealCounter)

        let quota: [Int: Int] = [1: state.upgrades.get(.auto1), 2: state.upgrades.get(.auto2),
                                 3: state.upgrades.get(.auto3), 4: state.upgrades.get(.auto4)]
        var autoEntries = [FoundWordEntry]()
        for len in 1...4 {
            let count = quota[len] ?? 0
            if count <= 0 { continue }
            let scored = valid.filter { $0.count == len }
                .map { w in (w, scoring.scoreWord(w, hand: cards, upgrades: state.upgrades, ante: state.ante,
                                                  prestigeChips: state.prestigeChips, extraMultiplier: scoreMultiplier)) }
                .sorted { $0.1.score != $1.1.score ? $0.1.score > $1.1.score : $0.0 < $1.0 }
                .prefix(count)
            for (w, res) in scored {
                let entry = FoundWordEntry(word: w, score: res.score, tags: res.colorBonus.tags,
                                           assignedColors: res.colorBonus.assignedCards.map { $0.color }, isAuto: true)
                hand.foundWords.append(entry)
                hand.handPoints += entry.score
                roundAutoWordsFound += 1
                bankPoints(entry.score, countAsWord: true, countAsClear: false)
                autoEntries.append(entry)
            }
        }

        if hand.isCleared && depth < 5 {
            let bonus = scoring.clearBonus(handPoints: hand.handPoints, upgrades: state.upgrades)
            bankPoints(bonus, countAsWord: false, countAsClear: true)
            roundHandsCleared += 1
            roundClearBonusTotal += bonus
            var (next, more) = dealAndApplyAutoWords(slot: slot, clearsSoFar: clearsSoFar + 1, depth: depth + 1)
            next.lastClearBanner = "★ AUTO-CLEARED +\(NumberFormat.fmt(bonus)) POT"
            autoEntries.append(contentsOf: more)
            return (next, autoEntries)
        }
        return (hand, autoEntries)
    }

    private func bankPoints(_ amount: Int64, countAsWord: Bool, countAsClear: Bool) {
        if amount <= 0 && !countAsWord && !countAsClear { return }
        roundPoints += amount
        let newLifetime = state.lifetimePointsThisRun + amount
        state.points += amount
        state.lifetimePointsThisRun = newLifetime
        state.totalLifetimePoints += amount
        state.ante = max(state.ante, scoring.anteForLifetimePoints(newLifetime))
        if countAsWord { state.totalWordsFound += 1 }
        if countAsClear { state.totalHandsCleared += 1 }
    }
}

// MARK: - Persistence

public protocol SaveStoring {
    func load() -> SaveState?
    func save(_ state: SaveState)
    func clear()
}

/// JSON save in UserDefaults (also usable with an in-memory suite for tests).
public final class UserDefaultsSaveStore: SaveStoring {
    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = "iwp.save.v1") {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> SaveState? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SaveState.self, from: data)
    }

    public func save(_ state: SaveState) {
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: key) }
    }

    public func clear() { defaults.removeObject(forKey: key) }
}

public enum SaveCoding {
    public static func serialize(_ s: SaveState) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        return (try? String(decoding: enc.encode(s), as: UTF8.self)) ?? "{}"
    }

    public static func deserialize(_ json: String) -> SaveState? {
        try? JSONDecoder().decode(SaveState.self, from: Data(json.utf8))
    }
}
