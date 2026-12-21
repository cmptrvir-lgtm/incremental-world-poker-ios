import Foundation

/// The `"ads"` block of balance.json (iOS / Google AdMob). Pure data, no SDK types.
public struct AdsConfig: Decodable, Equatable, Sendable {
    public struct IDs: Decodable, Equatable, Sendable {
        public let appId: String
        public let bannerUnitId: String
        public let interstitialUnitId: String
        public let rewardedUnitId: String
    }
    public struct Banner: Decodable, Equatable, Sendable {
        public let enabled: Bool
        public let position: String
        public let screens: [String]
        public let hideDuringActiveGameplay: Bool
    }
    public struct Interstitial: Decodable, Equatable, Sendable {
        public let enabled: Bool
        public let trigger: String
        public let graceRounds: Int
        public let everyNRounds: Int
        public let minSecondsBetween: Double
        public let skipIfRewardedWatchedWithinSec: Double
    }
    public struct DoubleRoundScore: Decodable, Equatable, Sendable {
        public let enabled: Bool
        public let screen: String
        public let multiplier: Double
        public let cooldownRounds: Int
        public let maxPerHour: Int
    }
    public struct BonusHandReroll: Decodable, Equatable, Sendable {
        public let enabled: Bool
        public let screen: String
        public let extraRerolls: Int
        public let maxPerRound: Int
        public let pauseTimerDuringAd: Bool
    }
    public struct ScoreBoost: Decodable, Equatable, Sendable {
        public let enabled: Bool
        public let screen: String
        public let multiplier: Double
        public let durationSec: Double
        public let maxStackSec: Double
    }
    public struct Rewarded: Decodable, Equatable, Sendable {
        public let doubleRoundScore: DoubleRoundScore
        public let bonusHandReroll: BonusHandReroll
        public let scoreBoost: ScoreBoost
    }
    public struct Placements: Decodable, Equatable, Sendable {
        public let banner: Banner
        public let interstitial: Interstitial
        public let rewarded: Rewarded
    }

    public let platforms: [String]
    public let provider: String
    public let useTestAds: Bool
    public let testIds: IDs
    public let liveIds: IDs
    public let placements: Placements
    public let offlineBehavior: String?

    public var enabledOnIOS: Bool { platforms.contains("ios") }
    public var banner: Banner { placements.banner }
    public var interstitial: Interstitial { placements.interstitial }
    public var doubleRoundScore: DoubleRoundScore { placements.rewarded.doubleRoundScore }
    public var bonusHandReroll: BonusHandReroll { placements.rewarded.bonusHandReroll }
    public var scoreBoost: ScoreBoost { placements.rewarded.scoreBoost }

    /// Google's official test IDs while `useTestAds` is true, otherwise your live AdMob IDs.
    public var activeIds: IDs { useTestAds ? testIds : liveIds }

    /// True for blank IDs or the `REPLACE_WITH_...` placeholders: the SDK is never asked to load those.
    public static func isPlaceholder(_ id: String) -> Bool {
        let t = id.trimmingCharacters(in: .whitespaces)
        return t.isEmpty || t.hasPrefix("REPLACE_WITH_")
    }

    public var hasUsableBannerID: Bool { !Self.isPlaceholder(activeIds.bannerUnitId) }
    public var hasUsableInterstitialID: Bool { !Self.isPlaceholder(activeIds.interstitialUnitId) }
    public var hasUsableRewardedID: Bool { !Self.isPlaceholder(activeIds.rewardedUnitId) }

    private struct Root: Decodable { let ads: AdsConfig? }

    /// Reads the `"ads"` block out of the full balance.json. Returns nil when the block is absent
    /// (as in the ad-free build's balance.json) or does not decode.
    public static func parse(balanceJSON data: Data) -> AdsConfig? {
        (try? JSONDecoder().decode(Root.self, from: data))?.ads
    }

    /// Everything off: used when balance.json has no usable ads block.
    public static let disabled: AdsConfig = {
        let json = """
        {"platforms":[],"provider":"none","useTestAds":true,
         "testIds":{"appId":"","bannerUnitId":"","interstitialUnitId":"","rewardedUnitId":""},
         "liveIds":{"appId":"","bannerUnitId":"","interstitialUnitId":"","rewardedUnitId":""},
         "placements":{
           "banner":{"enabled":false,"position":"bottom","screens":[],"hideDuringActiveGameplay":true},
           "interstitial":{"enabled":false,"trigger":"afterRoundSummary","graceRounds":3,"everyNRounds":4,"minSecondsBetween":180,"skipIfRewardedWatchedWithinSec":180},
           "rewarded":{
             "doubleRoundScore":{"enabled":false,"screen":"roundSummary","multiplier":2,"cooldownRounds":2,"maxPerHour":6},
             "bonusHandReroll":{"enabled":false,"screen":"gameplayWhenOutOfRerolls","extraRerolls":1,"maxPerRound":1,"pauseTimerDuringAd":true},
             "scoreBoost":{"enabled":false,"screen":"shop","multiplier":1.5,"durationSec":600,"maxStackSec":1800}}}}
        """
        // swiftlint:disable:next force_try
        return try! JSONDecoder().decode(AdsConfig.self, from: Data(json.utf8))
    }()
}
