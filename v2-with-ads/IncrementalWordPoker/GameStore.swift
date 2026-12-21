import SwiftUI
import Combine
import IWPEngine
import IWPAdPolicy

enum AppTab: Hashable { case play, shop, prestige }

struct Floater: Identifiable {
    enum Kind { case score, tag, pot, auto }
    let id = UUID()
    let text: String
    let kind: Kind
    let xOffset: CGFloat
    let startY: CGFloat
    let endY: CGFloat
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let isError: Bool
}

/// Observable wrapper around the pure `GameController`: drives the round clock, input state,
/// floating badges, persistence and haptics.
@MainActor
final class GameStore: ObservableObject {
    let config: BalanceConfig
    let controller: GameController
    private let saveStore: SaveStoring
    /// AdMob + ad cadence rules (v2). Every ad question goes through here and is false when offline.
    let ads: AdsCoordinator

    // Mirrored engine state
    @Published private(set) var state: SaveState
    @Published private(set) var hands: [HandState] = []
    @Published private(set) var activeHandIndex = 0
    @Published private(set) var isRoundActive = false
    @Published private(set) var rerollsRemaining = 0
    @Published private(set) var remainingSec: Double = 0
    @Published private(set) var totalSec: Double = 30
    @Published private(set) var roundPoints: Int64 = 0
    @Published private(set) var roundWords = 0
    /// Seconds left on the rewarded 1.5× Score Boost (0 = inactive).
    @Published private(set) var boostRemainingSec = 0
    /// Extra points from the rewarded "2× Round Score" ad for the summary currently shown.
    @Published private(set) var summaryBonus: Int64 = 0
    @Published private(set) var summaryDoubled = false

    // UI state
    @Published var tab: AppTab = .play
    @Published var selection: [Int] = []
    @Published var floaters: [Floater] = []
    @Published var toast: Toast?
    @Published var summary: RoundSummary?
    @Published var hintsVisible = true
    @Published var keyboardMode = false
    @Published var showSettings = false
    @Published var showWords = false
    @Published private(set) var pauseReasons: Set<String> = []

    private var timerTask: Task<Void, Never>?
    private var lastTick = Date()

    init(config: BalanceConfig, dictionary: WordDictionary, ads: AdsCoordinator,
         saveStore: SaveStoring = UserDefaultsSaveStore()) {
        let ctrl = GameController(config: config, dictionary: dictionary)
        if let saved = saveStore.load() { ctrl.loadSave(saved) }
        self.config = config
        self.saveStore = saveStore
        self.ads = ads
        self.controller = ctrl
        self.state = ctrl.state
        sync()
        refreshScoreBoost()
        startClock()
    }

    // MARK: Derived

    var isPaused: Bool { !pauseReasons.isEmpty }
    var scoring: ScoringEngine { controller.scoring }
    var activeHand: HandState? { hands.indices.contains(activeHandIndex) ? hands[activeHandIndex] : nil }
    var handsPerRound: Int { scoring.handsCount(upgrades: state.upgrades) }
    var nextRoundSeconds: Int { scoring.timerSeconds(upgrades: state.upgrades, ante: state.ante) }
    var anteMultiplier: Double { config.anteMultiplier(state.ante) }
    var prestigeMultiplier: Double { scoring.prestigeMultiplier(state.prestigeChips) }
    var affordableCount: Int { controller.affordableUpgradeCount() }
    var hintsForActive: [HintItem] { controller.hints(for: activeHandIndex) }

    var anteProgress: (current: Int64, target: Int64?, fraction: Double) {
        let cur = state.lifetimePointsThisRun
        guard let target = config.nextAnteTarget(state.ante) else { return (cur, nil, 1) }
        let prev: Int64 = state.ante >= 2 ? (config.nextAnteTarget(state.ante - 1) ?? 0) : 0
        let span = max(1, target - prev)
        return (cur, target, min(1, max(0, Double(cur - prev) / Double(span))))
    }

    var selectedWord: String {
        guard let hand = activeHand else { return "" }
        return String(selection.compactMap { hand.cards.indices.contains($0) ? hand.cards[$0].letter : nil })
    }

    enum PreviewStatus { case empty, valid, alreadyFound, notWord, notEnoughCards }

    var previewStatus: PreviewStatus {
        guard let hand = activeHand, !selection.isEmpty else { return .empty }
        let w = selectedWord
        if hand.foundWordSet.contains(w) { return .alreadyFound }
        return hand.validWords.contains(w) ? .valid : .notWord
    }

    /// Live score + colour bonus for the word currently being built (only when it is a real, unfound word).
    var previewResult: WordScoreResult? {
        guard let hand = activeHand, previewStatus == .valid else { return nil }
        return scoring.scoreWord(selectedWord, hand: hand.cards, upgrades: state.upgrades, ante: state.ante,
                                 prestigeChips: state.prestigeChips, extraMultiplier: controller.scoreMultiplier)
    }

    /// Letters + colours to draw in the preview strip.
    var previewTiles: [(letter: Character, color: CardColor)] {
        guard let hand = activeHand else { return [] }
        if let r = previewResult, r.colorBonus.assignedCards.count == selection.count {
            return r.colorBonus.assignedCards.map { (letter: $0.letter, color: $0.color) }
        }
        return selection.compactMap { hand.cards.indices.contains($0) ? (letter: hand.cards[$0].letter, color: hand.cards[$0].color) : nil }
    }

    // MARK: Sync / persistence

    func sync() {
        state = controller.state
        hands = controller.hands
        activeHandIndex = controller.activeHandIndex
        isRoundActive = controller.isRoundActive
        rerollsRemaining = controller.rerollsRemaining
        remainingSec = Double(controller.roundRemainingMs) / 1000
        totalSec = Double(controller.roundTotalMs) / 1000
        roundPoints = controller.roundPoints
        roundWords = controller.roundWordsFound
    }

    func save() { saveStore.save(controller.state) }

    // MARK: Pause handling

    func setPause(_ reason: String, _ on: Bool) {
        if on { pauseReasons.insert(reason) } else { pauseReasons.remove(reason) }
        lastTick = Date()
    }

    private func startClock() {
        lastTick = Date()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard let self else { return }
                self.clockTick()
            }
        }
    }

    private func clockTick() {
        let now = Date()
        let elapsed = min(0.5, now.timeIntervalSince(lastTick))
        lastTick = now
        refreshScoreBoost()
        guard isRoundActive, !isPaused, tab == .play, summary == nil, !showSettings else { return }
        if let s = controller.tickTimer(elapsedMs: Int64(elapsed * 1000)) {
            finishRound(with: s)
        } else {
            remainingSec = Double(controller.roundRemainingMs) / 1000
        }
    }

    // MARK: Round flow

    func startRound() {
        summary = nil
        selection = []
        ads.policy.onNewRoundStarted()
        refreshScoreBoost()
        let autos = controller.startRound()
        sync()
        Haptics.bump()
        announceAuto(autos)
    }

    func endRoundEarly() {
        guard isRoundActive else { return }
        finishRound(with: controller.finishRound())
    }

    private func finishRound(with s: RoundSummary) {
        ads.policy.onRoundCompleted()
        summaryBonus = 0
        summaryDoubled = false
        selection = []
        sync()
        save()
        Haptics.success()
        summary = s
    }

    /// What to do once the round-summary sheet has fully dismissed.
    enum SummaryNext { case close, nextRound, shop }
    private var pendingSummaryNext: SummaryNext = .close

    /// Closes the summary sheet and queues the follow-up action (runs from `summaryDidDismiss`).
    func closeSummary(_ next: SummaryNext) {
        pendingSummaryNext = next
        summary = nil
    }

    /// Called by the sheet's `onDismiss`, also for swipe-to-dismiss.
    /// v2: the interstitial (when due, loaded and online) plays here, after the sheet is fully gone.
    func summaryDidDismiss() {
        let next = pendingSummaryNext
        pendingSummaryNext = .close
        ads.presentInterstitialIfDue { [weak self] in self?.performSummaryNext(next) }
    }

    private func performSummaryNext(_ next: SummaryNext) {
        switch next {
        case .close: break
        case .nextRound: startRound()
        case .shop: tab = .shop
        }
    }

    // MARK: Input

    func selectHand(_ index: Int) {
        guard index != activeHandIndex else { return }
        controller.selectHand(index)
        selection = []
        sync()
    }

    func tapCard(hand: Int, card: Int) {
        guard isRoundActive, !isPaused else { return }
        if hand != activeHandIndex { selectHand(hand) }
        if let pos = selection.firstIndex(of: card) {
            selection.remove(at: pos)
        } else {
            selection.append(card)
        }
        Haptics.tap()
    }

    func backspace() {
        if !selection.isEmpty { selection.removeLast(); Haptics.tap() }
    }

    func clearSelection() { selection = [] }

    /// Keyboard entry: letters map onto unused cards of the active hand; letters that cannot be
    /// spelled from the hand are dropped as you type.
    func setTyped(_ text: String) {
        guard let hand = activeHand else { return }
        var used = Set<Int>()
        var picked = [Int]()
        for ch in text.uppercased() {
            guard ch.isLetter else { continue }
            // Each typed letter takes the first unused card of that letter (colour is auto-picked at scoring).
            if let idx = hand.cards.indices.first(where: { !used.contains($0) && hand.cards[$0].letter == ch }) {
                used.insert(idx)
                picked.append(idx)
            }
        }
        selection = picked
    }

    var typedText: String { selectedWord }

    func submit() {
        guard isRoundActive, !isPaused else { return }
        let word = selectedWord
        let handIdx = activeHandIndex
        switch controller.submitWord(word, handIndex: handIdx) {
        case .rejected(let reason):
            showToast(reason, error: true)
            Haptics.error()
        case .accepted(let entry, let cleared, let bonus, let newAnte, let autos):
            selection = []
            sync()
            Haptics.success()
            spawnFloater("+\(NumberFormat.fmt(entry.score))", .score, x: 0, from: 40, to: -40)
            for (i, t) in entry.tags.enumerated() {
                spawnFloater(t, .tag, x: CGFloat(i * 54 - 30), from: 8, to: -70)
            }
            if cleared {
                spawnFloater("CLEARED +\(NumberFormat.fmt(bonus)) POT", .pot, x: 0, from: -20, to: -110)
                Haptics.bump()
            }
            if let a = newAnte { showToast("ANTE \(a) reached! ×\(config.anteMultiplier(a)) scoring", error: false) }
            announceAuto(autos)
            save()
        }
    }

    func reroll(hand: Int) {
        guard isRoundActive, !isPaused, rerollsRemaining > 0 else { return }
        if let autos = controller.rerollHand(hand) {
            selection = []
            sync()
            Haptics.bump()
            announceAuto(autos)
        }
    }

    // MARK: Shop & prestige

    func buy(_ key: UpgradeKey) {
        if controller.buyUpgrade(key) {
            sync()
            save()
            Haptics.success()
        } else {
            Haptics.error()
        }
    }

    func prestige() -> Int64 {
        let earned = controller.performPrestige()
        selection = []
        sync()
        save()
        if earned > 0 { Haptics.success() }
        return earned
    }

    func resetAll() {
        controller.resetSave()
        saveStore.clear()
        selection = []
        summary = nil
        sync()
    }

    // MARK: Rewarded ads (v2)

    var canOfferDoubleRoundScore: Bool {
        guard let s = summary else { return false }
        return ads.canOfferDoubleRoundScore(round: s.roundNumber, alreadyDoubled: summaryDoubled, roundPoints: s.roundPoints)
    }

    var doubleRoundScorePreview: Int64 {
        guard let s = summary else { return 0 }
        return ads.policy.doubleRoundScoreBonus(roundPoints: s.roundPoints)
    }

    var canOfferBonusReroll: Bool {
        isRoundActive && ads.canOfferBonusHandReroll(rerollsRemaining: rerollsRemaining)
    }

    var canOfferScoreBoost: Bool { ads.canOfferScoreBoost() }

    /// Round Summary: watch an ad to add +100% of this round's points (2×).
    func watchAdForDoubleRoundScore() {
        guard let s = summary, canOfferDoubleRoundScore else { return }
        ads.showRewarded(onReward: { [weak self] in
            guard let self else { return }
            let extra = self.ads.policy.doubleRoundScoreBonus(roundPoints: s.roundPoints)
            self.controller.grantBonusPoints(extra)
            self.ads.policy.recordDoubleRoundScoreUsed(currentRound: s.roundNumber)
            self.summaryBonus = extra
            self.summaryDoubled = true
            self.sync()
            self.save()
            Haptics.success()
        }, onClosed: {})
    }

    /// Gameplay, only when out of rerolls: watch an ad for +1 hand reroll. The round clock is paused while the ad plays.
    func watchAdForBonusReroll() {
        guard canOfferBonusReroll else { return }
        let pause = ads.policy.shouldPauseTimerForBonusHandReroll
        if pause { setPause("ad", true) }
        ads.showRewarded(onReward: { [weak self] in
            guard let self else { return }
            self.controller.grantExtraRerolls(self.ads.policy.bonusHandRerollsGranted)
            self.ads.policy.recordBonusHandRerollUsed()
            self.sync()
            Haptics.success()
        }, onClosed: { [weak self] in
            if pause { self?.setPause("ad", false) }
        })
    }

    /// Shop: watch an ad for the 1.5× Score Boost (10 min per ad, stacks up to 30 min).
    func watchAdForScoreBoost() {
        guard canOfferScoreBoost else { return }
        ads.showRewarded(onReward: { [weak self] in
            guard let self else { return }
            self.ads.policy.recordScoreBoostUsed()
            self.refreshScoreBoost()
            Haptics.success()
        }, onClosed: {})
    }

    /// Keeps the engine's score multiplier and the HUD countdown in step with the boost clock.
    private func refreshScoreBoost() {
        let remaining = Int(ceil(ads.policy.scoreBoostRemainingSec()))
        let mult = remaining > 0 ? ads.policy.currentScoreBoostMultiplier() : 1.0
        if controller.scoreMultiplier != mult { controller.scoreMultiplier = mult }
        if remaining != boostRemainingSec { boostRemainingSec = remaining }
    }

    // MARK: Feedback helpers

    private func announceAuto(_ autos: [FoundWordEntry]) {
        guard !autos.isEmpty else { return }
        let total = autos.reduce(Int64(0)) { $0 + $1.score }
        spawnFloater("AUTO ×\(autos.count)  +\(NumberFormat.fmt(total))", .auto, x: 0, from: 20, to: -60)
    }

    func spawnFloater(_ text: String, _ kind: Floater.Kind, x: CGFloat, from: CGFloat, to: CGFloat) {
        let f = Floater(text: text, kind: kind, xOffset: x, startY: from, endY: to)
        floaters.append(f)
        let id = f.id
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            self?.floaters.removeAll { $0.id == id }
        }
    }

    func showToast(_ text: String, error: Bool) {
        let t = Toast(text: text, isError: error)
        toast = t
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if self?.toast == t { self?.toast = nil }
        }
    }
}
