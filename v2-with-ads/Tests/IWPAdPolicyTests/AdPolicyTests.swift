import XCTest
import IWPEngine
@testable import IWPAdPolicy

private let resources: URL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("IncrementalWordPoker/Resources")

private final class FakeClock {
    var t: Double = 1_800_000_000
    func now() -> Date { Date(timeIntervalSince1970: t) }
}

final class AdsConfigTests: XCTestCase {
    func balanceData() throws -> Data { try Data(contentsOf: resources.appendingPathComponent("balance.json")) }

    func testAdsBlockParsesWithGoogleIOSTestIDs() throws {
        let cfg = try XCTUnwrap(AdsConfig.parse(balanceJSON: try balanceData()))
        XCTAssertEqual(cfg.platforms, ["ios"])
        XCTAssertTrue(cfg.enabledOnIOS)
        XCTAssertEqual(cfg.provider, "google-admob")
        XCTAssertTrue(cfg.useTestAds)
        XCTAssertEqual(cfg.testIds.appId, "ca-app-pub-3940256099942544~1458002511")
        XCTAssertEqual(cfg.testIds.bannerUnitId, "ca-app-pub-3940256099942544/2435281174")
        XCTAssertEqual(cfg.testIds.interstitialUnitId, "ca-app-pub-3940256099942544/4411468910")
        XCTAssertEqual(cfg.testIds.rewardedUnitId, "ca-app-pub-3940256099942544/1712485313")
        XCTAssertEqual(cfg.activeIds, cfg.testIds)
        XCTAssertTrue(AdsConfig.isPlaceholder(cfg.liveIds.bannerUnitId))
        XCTAssertTrue(cfg.hasUsableBannerID && cfg.hasUsableInterstitialID && cfg.hasUsableRewardedID)

        XCTAssertEqual(cfg.banner.screens, ["shop", "roundSummary"])
        XCTAssertEqual(cfg.banner.position, "bottom")
        XCTAssertTrue(cfg.banner.hideDuringActiveGameplay)
        XCTAssertEqual(cfg.interstitial.graceRounds, 3)
        XCTAssertEqual(cfg.interstitial.everyNRounds, 4)
        XCTAssertEqual(cfg.interstitial.minSecondsBetween, 180)
        XCTAssertEqual(cfg.interstitial.skipIfRewardedWatchedWithinSec, 180)
        XCTAssertEqual(cfg.doubleRoundScore.multiplier, 2.0)
        XCTAssertEqual(cfg.doubleRoundScore.cooldownRounds, 2)
        XCTAssertEqual(cfg.doubleRoundScore.maxPerHour, 6)
        XCTAssertEqual(cfg.bonusHandReroll.extraRerolls, 1)
        XCTAssertEqual(cfg.bonusHandReroll.maxPerRound, 1)
        XCTAssertTrue(cfg.bonusHandReroll.pauseTimerDuringAd)
        XCTAssertEqual(cfg.scoreBoost.multiplier, 1.5)
        XCTAssertEqual(cfg.scoreBoost.durationSec, 600)
        XCTAssertEqual(cfg.scoreBoost.maxStackSec, 1800)
    }

    func testLiveIDsAreUsedWhenTestAdsOffAndPlaceholdersAreNeverLoaded() throws {
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: try balanceData()) as? [String: Any])
        var ads = try XCTUnwrap(obj["ads"] as? [String: Any])
        ads["useTestAds"] = false
        obj["ads"] = ads
        let data = try JSONSerialization.data(withJSONObject: obj)
        let cfg = try XCTUnwrap(AdsConfig.parse(balanceJSON: data))
        XCTAssertEqual(cfg.activeIds, cfg.liveIds)
        XCTAssertFalse(cfg.hasUsableBannerID)
        XCTAssertFalse(cfg.hasUsableInterstitialID)
        XCTAssertFalse(cfg.hasUsableRewardedID)
    }

    func testBalanceWithoutAdsBlockYieldsNilAndDisabledConfigIsInert() throws {
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: try balanceData()) as? [String: Any])
        obj.removeValue(forKey: "ads")
        XCTAssertNil(AdsConfig.parse(balanceJSON: try JSONSerialization.data(withJSONObject: obj)))
        let off = AdsConfig.disabled
        let p = AdPolicy(config: off)
        XCTAssertFalse(off.enabledOnIOS)
        XCTAssertFalse(p.shouldShowBanner(screen: "shop"))
        XCTAssertFalse(p.shouldShowInterstitial(isAdReady: true))
        XCTAssertFalse(p.canOfferScoreBoost(isRewardedReady: true))
        XCTAssertFalse(p.canOfferBonusHandReroll(rerollsRemaining: 0, isRewardedReady: true))
        XCTAssertFalse(p.canOfferDoubleRoundScore(currentRound: 1, alreadyDoubledThisRound: false, roundPoints: 5, isRewardedReady: true))
    }

    func testEngineStillLoadsSameBalanceFileWithAdsBlock() throws {
        let cfg = try BalanceConfig.load(url: resources.appendingPathComponent("balance.json"))
        XCTAssertEqual(cfg.version, "0.2-proposed")
        XCTAssertEqual(cfg.upgradeSpecs.count, 17)
    }
}

final class AdPolicyTests: XCTestCase {
    private var clock = FakeClock()
    private var policy: AdPolicy!

    override func setUpWithError() throws {
        clock = FakeClock()
        let data = try Data(contentsOf: resources.appendingPathComponent("balance.json"))
        let cfg = try XCTUnwrap(AdsConfig.parse(balanceJSON: data))
        policy = AdPolicy(config: cfg, clock: { [clock] in clock.now() })
    }

    private func completeRounds(_ n: Int) { for _ in 0..<n { policy.onRoundCompleted() } }

    func testBannerOnlyOnShopAndRoundSummary() {
        XCTAssertTrue(policy.shouldShowBanner(screen: "shop"))
        XCTAssertTrue(policy.shouldShowBanner(screen: "roundSummary"))
        XCTAssertFalse(policy.shouldShowBanner(screen: "gameplay"))
        XCTAssertFalse(policy.shouldShowBanner(screen: "prestige"))
    }

    func testInterstitialHonoursGraceRoundsAndEveryFourRounds() {
        completeRounds(3)
        XCTAssertFalse(policy.shouldShowInterstitial(isAdReady: true), "3 grace rounds")
        completeRounds(1)  // 4
        XCTAssertFalse(policy.shouldShowInterstitial(isAdReady: false), "must never fire without a loaded ad")
        XCTAssertTrue(policy.shouldShowInterstitial(isAdReady: true))
        policy.recordInterstitialShown()

        clock.t += 1000
        completeRounds(3)  // 7: only 3 since last
        XCTAssertFalse(policy.shouldShowInterstitial(isAdReady: true))
        completeRounds(1)  // 8
        XCTAssertTrue(policy.shouldShowInterstitial(isAdReady: true))
    }

    func testInterstitialMinSecondsBetweenAndStaysDueWhenSkipped() {
        completeRounds(4)
        policy.recordInterstitialShown()
        completeRounds(4)  // round-due again, but only 0s elapsed
        XCTAssertFalse(policy.shouldShowInterstitial(isAdReady: true))
        clock.t += 179
        XCTAssertFalse(policy.shouldShowInterstitial(isAdReady: true))
        clock.t += 2
        XCTAssertTrue(policy.shouldShowInterstitial(isAdReady: true))
        completeRounds(1)   // still due next round if it was skipped
        XCTAssertTrue(policy.shouldShowInterstitial(isAdReady: true))
    }

    func testInterstitialSkippedRightAfterARewardedAd() {
        completeRounds(4)
        policy.recordScoreBoostUsed()   // a rewarded ad was just watched
        XCTAssertFalse(policy.shouldShowInterstitial(isAdReady: true))
        clock.t += 179
        XCTAssertFalse(policy.shouldShowInterstitial(isAdReady: true))
        clock.t += 2
        XCTAssertTrue(policy.shouldShowInterstitial(isAdReady: true))
    }

    func testDoubleRoundScoreCooldownMaxPerHourAndBonusMath() {
        XCTAssertTrue(policy.canOfferDoubleRoundScore(currentRound: 5, alreadyDoubledThisRound: false, roundPoints: 100, isRewardedReady: true))
        XCTAssertFalse(policy.canOfferDoubleRoundScore(currentRound: 5, alreadyDoubledThisRound: false, roundPoints: 100, isRewardedReady: false), "offline / not loaded hides it")
        XCTAssertFalse(policy.canOfferDoubleRoundScore(currentRound: 5, alreadyDoubledThisRound: true, roundPoints: 100, isRewardedReady: true))
        XCTAssertFalse(policy.canOfferDoubleRoundScore(currentRound: 5, alreadyDoubledThisRound: false, roundPoints: 0, isRewardedReady: true))
        XCTAssertEqual(policy.doubleRoundScoreBonus(roundPoints: 101), 101)    // 2x => +100% of the round
        XCTAssertEqual(policy.doubleRoundScoreBonus(roundPoints: 0), 0)

        policy.recordDoubleRoundScoreUsed(currentRound: 5)
        XCTAssertFalse(policy.canOfferDoubleRoundScore(currentRound: 6, alreadyDoubledThisRound: false, roundPoints: 50, isRewardedReady: true), "cooldown 2 rounds")
        XCTAssertTrue(policy.canOfferDoubleRoundScore(currentRound: 7, alreadyDoubledThisRound: false, roundPoints: 50, isRewardedReady: true))

        // Hourly cap: 6 per rolling hour.
        var round = 7
        for _ in 0..<5 {
            policy.recordDoubleRoundScoreUsed(currentRound: round)
            round += 2
            clock.t += 60
        }
        XCTAssertEqual(policy.state.doubleScoreTimestampsSec.count, 6)
        XCTAssertFalse(policy.canOfferDoubleRoundScore(currentRound: round + 5, alreadyDoubledThisRound: false, roundPoints: 50, isRewardedReady: true))
        clock.t += 3600
        XCTAssertTrue(policy.canOfferDoubleRoundScore(currentRound: round + 5, alreadyDoubledThisRound: false, roundPoints: 50, isRewardedReady: true))
    }

    func testBonusHandRerollOnlyWhenOutOfRerollsAndOncePerRound() {
        XCTAssertFalse(policy.canOfferBonusHandReroll(rerollsRemaining: 2, isRewardedReady: true))
        XCTAssertFalse(policy.canOfferBonusHandReroll(rerollsRemaining: 0, isRewardedReady: false))
        XCTAssertTrue(policy.canOfferBonusHandReroll(rerollsRemaining: 0, isRewardedReady: true))
        XCTAssertEqual(policy.bonusHandRerollsGranted, 1)
        XCTAssertTrue(policy.shouldPauseTimerForBonusHandReroll)
        policy.recordBonusHandRerollUsed()
        XCTAssertFalse(policy.canOfferBonusHandReroll(rerollsRemaining: 0, isRewardedReady: true), "max 1 per round")
        policy.onNewRoundStarted()
        XCTAssertTrue(policy.canOfferBonusHandReroll(rerollsRemaining: 0, isRewardedReady: true))
    }

    func testScoreBoostStacksUpToThirtyMinutesAndExpires() {
        XCTAssertEqual(policy.currentScoreBoostMultiplier(), 1.0)
        XCTAssertTrue(policy.canOfferScoreBoost(isRewardedReady: true))
        XCTAssertFalse(policy.canOfferScoreBoost(isRewardedReady: false))

        XCTAssertEqual(policy.recordScoreBoostUsed(), 600, accuracy: 0.001)
        XCTAssertEqual(policy.currentScoreBoostMultiplier(), 1.5)
        XCTAssertEqual(policy.recordScoreBoostUsed(), 1200, accuracy: 0.001)
        XCTAssertEqual(policy.recordScoreBoostUsed(), 1800, accuracy: 0.001)
        XCTAssertFalse(policy.canOfferScoreBoost(isRewardedReady: true), "30 min cap reached")
        XCTAssertEqual(policy.recordScoreBoostUsed(), 1800, accuracy: 0.001, "never beyond cap")

        clock.t += 601
        XCTAssertEqual(policy.scoreBoostRemainingSec(), 1199, accuracy: 0.001)
        XCTAssertTrue(policy.canOfferScoreBoost(isRewardedReady: true))
        clock.t += 1199
        XCTAssertEqual(policy.currentScoreBoostMultiplier(), 1.0)
        XCTAssertEqual(policy.scoreBoostRemainingSec(), 0, accuracy: 0.001)
    }

    func testStatePersistsAndOnChangeFires() throws {
        var fired = 0
        policy.onChange = { fired += 1 }
        completeRounds(5)
        policy.recordInterstitialShown()
        policy.recordScoreBoostUsed()
        XCTAssertEqual(fired, 7)
        let data = try XCTUnwrap(policy.encodedState())
        let restored = AdPolicy.decodeState(data)
        XCTAssertEqual(restored, policy.state)
        XCTAssertEqual(AdPolicy.decodeState(nil), AdPolicy.State())
        XCTAssertEqual(AdPolicy.decodeState(Data("garbage".utf8)), AdPolicy.State())
    }
}
