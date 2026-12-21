import SwiftUI
import Combine
import IWPAdPolicy

/// Glue between the pure `AdPolicy` rules and the `AdManager` (SDK). Every question the UI asks
/// ("show a banner?", "offer the rewarded button?") is answered here, and every answer is `false`
/// when offline, not loaded, or disabled, so ads can never block or break gameplay.
@MainActor
final class AdsCoordinator: ObservableObject {
    static let stateKey = "iwp.ads.state.v1"

    let config: AdsConfig
    let policy: AdPolicy
    let manager: AdManager
    private var forward: AnyCancellable?

    init(config: AdsConfig?, defaults: UserDefaults = .standard) {
        let cfg = config ?? .disabled
        self.config = cfg
        let saved = AdPolicy.decodeState(defaults.data(forKey: Self.stateKey))
        let policy = AdPolicy(config: cfg, state: saved)
        policy.onChange = { [unowned policy] in
            if let data = policy.encodedState() { defaults.set(data, forKey: AdsCoordinator.stateKey) }
        }
        self.policy = policy
        self.manager = AdManager(config: cfg)
        forward = manager.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    /// ATT prompt, then SDK start (call once the app is active).
    func start() async { await manager.start() }

    // MARK: Readiness

    private var rewardedAvailable: Bool { manager.rewardedReady && manager.isOnline }
    private var interstitialAvailable: Bool { manager.interstitialReady && manager.isOnline }

    // MARK: Banner

    func shouldShowBanner(screen: String) -> Bool {
        manager.canShowBanners && policy.shouldShowBanner(screen: screen)
    }

    // MARK: Interstitial after the Round Summary

    /// Runs `completion` once the (optional) interstitial is finished. When the cadence says no, or no ad is
    /// loaded, or we are offline, `completion` runs immediately.
    func presentInterstitialIfDue(completion: @escaping () -> Void) {
        guard policy.shouldShowInterstitial(isAdReady: interstitialAvailable) else {
            completion()
            return
        }
        manager.presentInterstitial(onPresented: { [weak self] in
            self?.policy.recordInterstitialShown()
        }, completion: completion)
    }

    // MARK: Rewarded offers (all hide when not ready / offline)

    func canOfferDoubleRoundScore(round: Int, alreadyDoubled: Bool, roundPoints: Int64) -> Bool {
        policy.canOfferDoubleRoundScore(currentRound: round, alreadyDoubledThisRound: alreadyDoubled,
                                        roundPoints: roundPoints, isRewardedReady: rewardedAvailable)
    }

    func canOfferBonusHandReroll(rerollsRemaining: Int) -> Bool {
        policy.canOfferBonusHandReroll(rerollsRemaining: rerollsRemaining, isRewardedReady: rewardedAvailable)
    }

    func canOfferScoreBoost() -> Bool {
        policy.canOfferScoreBoost(isRewardedReady: rewardedAvailable)
    }

    func showRewarded(onReward: @escaping () -> Void, onClosed: @escaping () -> Void) {
        manager.presentRewarded(onReward: onReward, onClosed: onClosed)
    }
}
