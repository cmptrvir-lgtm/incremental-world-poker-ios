import Foundation

/// Pure ad-cadence rules (no SDK, no UI), ported from Android's `AdPolicyEngine`:
/// banner screens, interstitial grace / every-N / spacing / rewarded-skip, and the three
/// rewarded placements (Double Round Score, Bonus Hand Reroll, Score Boost).
/// The clock is injectable so every rule is unit-testable.
public final class AdPolicy {
    /// Everything that must survive an app restart.
    public struct State: Codable, Equatable, Sendable {
        public var totalRoundsCompleted = 0
        public var lastInterstitialRound = 0
        public var lastInterstitialEpochSec: Double = 0
        public var lastRewardedEpochSec: Double = 0
        public var lastDoubleScoreRound = 0
        public var doubleScoreTimestampsSec: [Double] = []
        public var scoreBoostExpiresEpochSec: Double = 0
        public var bonusRerollsUsedThisRound = 0
        public init() {}
    }

    public let config: AdsConfig
    public private(set) var state: State
    private let clock: () -> Date
    /// Called after every state change (the app persists the state here).
    public var onChange: (() -> Void)?

    public init(config: AdsConfig, state: State = State(), clock: @escaping () -> Date = Date.init) {
        self.config = config
        self.state = state
        self.clock = clock
    }

    public func nowSec() -> Double { clock().timeIntervalSince1970 }

    private func changed() { onChange?() }

    // MARK: Rounds

    public func onNewRoundStarted() {
        state.bonusRerollsUsedThisRound = 0
        changed()
    }

    public func onRoundCompleted() {
        state.totalRoundsCompleted += 1
        changed()
    }

    // MARK: Banner

    /// Banners live at the bottom of the Shop and Round Summary screens, never during gameplay.
    public func shouldShowBanner(screen: String) -> Bool {
        guard config.enabledOnIOS, config.banner.enabled else { return false }
        if screen == "gameplay" && config.banner.hideDuringActiveGameplay { return false }
        return config.banner.screens.contains(screen)
    }

    // MARK: Interstitial (after the Round Summary)

    public func shouldShowInterstitial(isAdReady: Bool) -> Bool {
        guard config.enabledOnIOS, config.interstitial.enabled, isAdReady else { return false }
        let cfg = config.interstitial
        if state.totalRoundsCompleted <= cfg.graceRounds { return false }

        let roundDue: Bool
        if state.lastInterstitialRound == 0 {
            roundDue = state.totalRoundsCompleted > cfg.graceRounds
        } else {
            roundDue = (state.totalRoundsCompleted - state.lastInterstitialRound) >= cfg.everyNRounds
        }
        if !roundDue { return false }

        let now = nowSec()
        if state.lastInterstitialEpochSec > 0, now - state.lastInterstitialEpochSec < cfg.minSecondsBetween { return false }
        if state.lastRewardedEpochSec > 0, now - state.lastRewardedEpochSec < cfg.skipIfRewardedWatchedWithinSec { return false }
        return true
    }

    public func recordInterstitialShown() {
        state.lastInterstitialRound = state.totalRoundsCompleted
        state.lastInterstitialEpochSec = nowSec()
        changed()
    }

    // MARK: Rewarded: 2x Round Score (Round Summary)

    public func canOfferDoubleRoundScore(currentRound: Int, alreadyDoubledThisRound: Bool,
                                         roundPoints: Int64, isRewardedReady: Bool) -> Bool {
        let cfg = config.doubleRoundScore
        guard config.enabledOnIOS, cfg.enabled, isRewardedReady else { return false }
        if alreadyDoubledThisRound || roundPoints <= 0 { return false }
        if state.lastDoubleScoreRound > 0, currentRound - state.lastDoubleScoreRound < cfg.cooldownRounds { return false }
        pruneDoubleScoreTimestamps()
        return state.doubleScoreTimestampsSec.count < cfg.maxPerHour
    }

    /// Extra points granted by the ad: floor(roundPoints * (multiplier - 1)).
    public func doubleRoundScoreBonus(roundPoints: Int64) -> Int64 {
        Int64(floor(Double(roundPoints) * (config.doubleRoundScore.multiplier - 1.0)))
    }

    public func recordDoubleRoundScoreUsed(currentRound: Int) {
        let now = nowSec()
        state.lastDoubleScoreRound = currentRound
        pruneDoubleScoreTimestamps()
        state.doubleScoreTimestampsSec.append(now)
        state.lastRewardedEpochSec = now
        changed()
    }

    private func pruneDoubleScoreTimestamps() {
        let cutoff = nowSec() - 3600
        state.doubleScoreTimestampsSec.removeAll { $0 < cutoff }
    }

    // MARK: Rewarded: +1 Hand Reroll (gameplay, only when out of rerolls)

    public func canOfferBonusHandReroll(rerollsRemaining: Int, isRewardedReady: Bool) -> Bool {
        let cfg = config.bonusHandReroll
        guard config.enabledOnIOS, cfg.enabled, isRewardedReady else { return false }
        if rerollsRemaining > 0 { return false }
        return state.bonusRerollsUsedThisRound < cfg.maxPerRound
    }

    public var shouldPauseTimerForBonusHandReroll: Bool { config.bonusHandReroll.pauseTimerDuringAd }
    public var bonusHandRerollsGranted: Int { config.bonusHandReroll.extraRerolls }

    public func recordBonusHandRerollUsed() {
        state.bonusRerollsUsedThisRound += 1
        state.lastRewardedEpochSec = nowSec()
        changed()
    }

    // MARK: Rewarded: 1.5x Score Boost (Shop, stackable)

    public func scoreBoostRemainingSec() -> Double {
        max(0, state.scoreBoostExpiresEpochSec - nowSec())
    }

    public func currentScoreBoostMultiplier() -> Double {
        scoreBoostRemainingSec() > 0 ? config.scoreBoost.multiplier : 1.0
    }

    public func canOfferScoreBoost(isRewardedReady: Bool) -> Bool {
        guard config.enabledOnIOS, config.scoreBoost.enabled, isRewardedReady else { return false }
        return scoreBoostRemainingSec() < config.scoreBoost.maxStackSec
    }

    /// Adds `durationSec` to the running boost, capped at `maxStackSec` from now. Returns seconds remaining.
    @discardableResult
    public func recordScoreBoostUsed() -> Double {
        let cfg = config.scoreBoost
        let now = nowSec()
        let base = max(now, state.scoreBoostExpiresEpochSec)
        state.scoreBoostExpiresEpochSec = min(now + cfg.maxStackSec, base + cfg.durationSec)
        state.lastRewardedEpochSec = now
        changed()
        return scoreBoostRemainingSec()
    }

    // MARK: Persistence helpers

    public func encodedState() -> Data? { try? JSONEncoder().encode(state) }

    public static func decodeState(_ data: Data?) -> State {
        guard let data, let s = try? JSONDecoder().decode(State.self, from: data) else { return State() }
        return s
    }
}
