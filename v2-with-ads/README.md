# Incremental Word Poker — iOS (v2, with ads)

The ad-supported update of **IWP for iOS**. Gameplay, balance (`0.2-proposed`), engine and UI are identical to
`../v1-ad-free`; this version adds **Google AdMob** (Google Mobile Ads SDK via Swift Package Manager) using the same
placement rules as the Android build. **Everything ships with Google's test ad IDs** — no real ads are served until you swap in live IDs (below).

* iOS 16+ (iPhone and iPad), Swift 5 language mode, **Xcode 16 or newer** (CI uses `macos-15`)
* Google Mobile Ads SDK 13.x — `https://github.com/googleads/swift-package-manager-google-mobile-ads.git`, product `GoogleMobileAds`
  (resolved by Xcode on first open; needs internet once)

## Open and run (macOS + Xcode required)

1. Unzip and open `IncrementalWordPoker.xcodeproj`.
2. Xcode resolves the local package `IWPEngine` and downloads `GoogleMobileAds` (File ▸ Packages ▸ Resolve Package Versions if it does not start by itself).
3. Pick the **IncrementalWordPoker** scheme + an iPhone simulator, press **Run**. Test banners / interstitials / rewarded videos appear.
4. Device / TestFlight: Signing & Capabilities ▸ choose your Team (bundle id `com.brandon.incrementalwordpoker`), then Product ▸ Archive.

`swift test` (macOS or Linux) runs **41** tests: the 29 engine tests from v1 + 12 for the pure ad-rule module `IWPAdPolicy`.
The AdMob SDK itself only links into the app target; the ad rules are isolated so they can be unit tested.

## Ad placements (from `"ads"` in `balance.json`)

| Placement | Where | Rule |
| --- | --- | --- |
| Banner | bottom of **Shop** and **Round Summary** | never during active gameplay; hidden while offline / not loaded |
| Interstitial | right after the Round Summary sheet is dismissed | none during the first **3** rounds, then every **4** rounds, at least **180 s** apart, skipped if a rewarded ad was watched in the last **180 s** |
| Rewarded — **2× Round Score** | Round Summary | adds +100 % of that round's points to the bank; once per round, 2-round cooldown, max 6/hour |
| Rewarded — **Bonus Hand Reroll** | gameplay, only when out of rerolls | +1 reroll, max once per round; the round timer is paused while the ad plays |
| Rewarded — **Score Boost** | Shop | 1.5× all word scores for 10 min per ad, stacks up to 30 min; HUD countdown pill |

**Offline / failure behaviour** — rewarded buttons are only shown when an ad is loaded *and* the device is online; banners and
interstitials are skipped silently. Ads never block gameplay, and every ad completion callback fires exactly once so flow
(next round, shop) always continues.

## Switching to live ads

1. Create the app and 3 units in AdMob (banner, interstitial, rewarded) for iOS.
2. `IncrementalWordPoker/Resources/balance.json` → `"ads"`: fill `liveIds` (`appId`, `bannerUnitId`, `interstitialUnitId`, `rewardedUnitId`) and set `"useTestAds": false`.
3. `IncrementalWordPoker/Info.plist` → set `GADApplicationIdentifier` to your **live AdMob app id** (the SDK reads this from the plist, not from the JSON).
4. Add Google's full SKAdNetwork list to `SKAdNetworkItems` (only `cstr6suwn9.skadnetwork` is included): https://developers.google.com/admob/ios/quick-start#update_your_infoplist
5. Before App Store submission: complete the App Privacy questions (Advertising Data / Device ID) and, for EU/UK users, set up Google's UMP consent message in AdMob (Privacy & messaging). The ATT prompt itself is already implemented.
6. Remove/guard test devices; never click your own live ads.

## Exact v1 → v2 differences

New files:
* `Sources/IWPAdPolicy/AdsConfig.swift`, `AdPolicy.swift` — pure-Foundation ad config model + cadence/cooldown rules (port of the Android `AdPolicyEngine`)
* `Tests/IWPAdPolicyTests/AdPolicyTests.swift` — 12 tests (grace, every-N, min seconds, rewarded skip, cooldown, per-hour cap, reroll cap, boost stacking, config decoding)
* `IncrementalWordPoker/Ads/AdManager.swift` — Google Mobile Ads wrapper (SDK start after ATT, load/show interstitial + rewarded, offline monitor via `NWPathMonitor`); contains an `#if canImport(GoogleMobileAds)` no-op stub so the project still compiles without the SDK
* `IncrementalWordPoker/Ads/AdsCoordinator.swift` — the single place the UI asks "may I show X?" (policy + loaded + online)
* `IncrementalWordPoker/Ads/BannerAdView.swift` — `BannerView` wrapper, collapses to zero height when no ad

Changed files:
* `Package.swift` — adds the `IWPAdPolicy` library + test target
* `project.yml` / `IncrementalWordPoker.xcodeproj` — adds the GoogleMobileAds package, `IWPAdPolicy` product, version 1.1.0 (build 2)
* `IncrementalWordPoker/Info.plist` — adds `GADApplicationIdentifier` (Google test app id), `NSUserTrackingUsageDescription`, `SKAdNetworkItems` (`cstr6suwn9.skadnetwork`)
* `IncrementalWordPoker/Resources/balance.json` — adds the `"ads"` block; all gameplay values untouched
* `IncrementalWordPokerApp.swift` — creates the ad manager, requests ATT on launch (then starts the SDK)
* `GameStore.swift` — ad hooks: round counters, interstitial after summary dismiss, rewarded actions, score-boost clock
* `Views/RootView.swift` — Score Boost HUD pill, banner slot wiring
* `Views/PlayView.swift` — "Watch ad: +1 reroll" when out of rerolls
* `Views/ShopView.swift` — Score Boost card + bottom banner
* `Views/RoundSummarySheet.swift` — "Watch ad: 2× round score" button + banner
* Engine (`Sources/IWPEngine`): **byte-identical to v1** — the hooks the ads use (`scoreMultiplier`, `grantBonusPoints`, `grantExtraRerolls`) already exist in v1 and are simply never called there.

Re-create the diff yourself with `diff -ru ../v1-ad-free . -x .build -x IncrementalWordPoker.xcodeproj`.

## Notes

* CI for this folder lives at the repo root: `../.github/workflows/ios-build.yml` (`macos-15`, `swift test`, unsigned device build, sideloadable IPA).
* Authored on Linux: the engine and ad-policy modules were compiled and unit-tested with Swift 6.0.3; the SwiftUI layer, the AdMob glue and the `.xcodeproj`
  could only be syntax-checked / structurally validated here. The first Xcode build is the real test — send any compiler errors back and they are quick fixes.
* The Google Mobile Ads glue targets the 13.x Swift API (`MobileAds`, `InterstitialAd`, `RewardedAd`, `BannerView`).
