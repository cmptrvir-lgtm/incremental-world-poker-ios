import Foundation
import Network
import UIKit
import IWPAdPolicy
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

/// Owns the AdMob SDK: App Tracking Transparency prompt, SDK start, preloading / presenting
/// interstitial and rewarded ads, and connectivity.
///
/// If the `GoogleMobileAds` module is not linked (unit-test hosts, SwiftUI previews, a build without the
/// Swift package), the `#else` branches turn this into an inert stub: nothing is ever "ready", every
/// present call completes immediately, and gameplay is never blocked.
@MainActor
final class AdManager: NSObject, ObservableObject {
    let config: AdsConfig

    @Published private(set) var isOnline = true
    @Published private(set) var interstitialReady = false
    @Published private(set) var rewardedReady = false
    @Published private(set) var sdkStarted = false

    private var started = false
    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "iwp.ads.network")

    /// Loaded ads expire server-side after about an hour; treat older ones as not ready and reload.
    private let maxAdAge: TimeInterval = 55 * 60

    #if canImport(GoogleMobileAds)
    private var interstitial: InterstitialAd?
    private var interstitialLoadedAt = Date.distantPast
    private var rewarded: RewardedAd?
    private var rewardedLoadedAt = Date.distantPast
    private var loadingInterstitial = false
    private var loadingRewarded = false
    private var interstitialFailures = 0
    private var rewardedFailures = 0
    private var fullScreenHandler: FullScreenHandler?
    #endif

    static var sdkLinked: Bool {
        #if canImport(GoogleMobileAds)
        return true
        #else
        return false
        #endif
    }

    init(config: AdsConfig) {
        self.config = config
        super.init()
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.networkChanged(online: online) }
        }
        monitor.start(queue: monitorQueue)
    }

    // MARK: Start (ATT, then SDK)

    /// Safe to call repeatedly; only the first call does anything.
    func start() async {
        guard !started, config.enabledOnIOS else { return }
        started = true
        await requestTrackingAuthorizationIfNeeded()
        startSDK()
    }

    private func requestTrackingAuthorizationIfNeeded() async {
        #if canImport(AppTrackingTransparency)
        guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
        // The prompt only appears once the app is active; give the first frame a moment.
        try? await Task.sleep(nanoseconds: 800_000_000)
        _ = await ATTrackingManager.requestTrackingAuthorization()
        #endif
    }

    private func startSDK() {
        #if canImport(GoogleMobileAds)
        MobileAds.shared.start { [weak self] _ in
            Task { @MainActor in
                self?.sdkStarted = true
                self?.preloadAll()
            }
        }
        #endif
    }

    private func networkChanged(online: Bool) {
        isOnline = online
        if online { preloadAll() }
    }

    func preloadAll() {
        loadInterstitial()
        loadRewarded()
    }

    // MARK: Eligibility used by the UI

    /// Banners are only worth laying out when the SDK is up, we are online and the unit ID is real.
    var canShowBanners: Bool {
        Self.sdkLinked && sdkStarted && isOnline && config.enabledOnIOS && config.banner.enabled && config.hasUsableBannerID
    }

    // MARK: Loading

    #if canImport(GoogleMobileAds)

    private func isFresh(_ date: Date) -> Bool { Date().timeIntervalSince(date) < maxAdAge }

    private func retryDelay(_ failures: Int) -> UInt64 {
        let seconds = min(60.0, 5.0 * pow(2.0, Double(max(0, failures - 1))))
        return UInt64(seconds * 1_000_000_000)
    }

    private func loadInterstitial() {
        guard sdkStarted, isOnline, config.enabledOnIOS, config.interstitial.enabled,
              config.hasUsableInterstitialID, !loadingInterstitial else { return }
        if interstitial != nil, isFresh(interstitialLoadedAt) { return }
        interstitial = nil
        interstitialReady = false
        loadingInterstitial = true
        let unitID = config.activeIds.interstitialUnitId
        Task { [weak self] in
            do {
                let ad = try await InterstitialAd.load(with: unitID, request: Request())
                guard let self else { return }
                self.interstitial = ad
                self.interstitialLoadedAt = Date()
                self.interstitialFailures = 0
                self.loadingInterstitial = false
                self.interstitialReady = true
            } catch {
                guard let self else { return }
                self.loadingInterstitial = false
                self.interstitialFailures += 1
                self.interstitialReady = false
                try? await Task.sleep(nanoseconds: self.retryDelay(self.interstitialFailures))
                self.loadInterstitial()
            }
        }
    }

    private func loadRewarded() {
        guard sdkStarted, isOnline, config.enabledOnIOS, config.hasUsableRewardedID, !loadingRewarded else { return }
        if rewarded != nil, isFresh(rewardedLoadedAt) { return }
        rewarded = nil
        rewardedReady = false
        loadingRewarded = true
        let unitID = config.activeIds.rewardedUnitId
        Task { [weak self] in
            do {
                let ad = try await RewardedAd.load(with: unitID, request: Request())
                guard let self else { return }
                self.rewarded = ad
                self.rewardedLoadedAt = Date()
                self.rewardedFailures = 0
                self.loadingRewarded = false
                self.rewardedReady = true
            } catch {
                guard let self else { return }
                self.loadingRewarded = false
                self.rewardedFailures += 1
                self.rewardedReady = false
                try? await Task.sleep(nanoseconds: self.retryDelay(self.rewardedFailures))
                self.loadRewarded()
            }
        }
    }

    // MARK: Presenting

    /// Shows the preloaded interstitial. `completion` always runs exactly once (also when nothing is ready).
    func presentInterstitial(onPresented: @escaping () -> Void, completion: @escaping () -> Void) {
        guard let ad = interstitial, isFresh(interstitialLoadedAt), let vc = Self.topViewController() else {
            interstitial = nil
            interstitialReady = false
            loadInterstitial()
            completion()
            return
        }
        interstitial = nil
        interstitialReady = false
        let handler = FullScreenHandler(onPresented: onPresented) { [weak self] in
            self?.fullScreenHandler = nil
            self?.loadInterstitial()
            completion()
        }
        fullScreenHandler = handler
        ad.fullScreenContentDelegate = handler
        ad.present(from: vc)
    }

    /// Shows the preloaded rewarded ad. `onReward` fires when the user earns the reward;
    /// `onClosed` always fires once at the end (dismissed, failed to present, or nothing loaded).
    func presentRewarded(onReward: @escaping () -> Void, onClosed: @escaping () -> Void) {
        guard let ad = rewarded, isFresh(rewardedLoadedAt), let vc = Self.topViewController() else {
            rewarded = nil
            rewardedReady = false
            loadRewarded()
            onClosed()
            return
        }
        rewarded = nil
        rewardedReady = false
        let handler = FullScreenHandler(onPresented: {}) { [weak self] in
            self?.fullScreenHandler = nil
            self?.loadRewarded()
            onClosed()
        }
        fullScreenHandler = handler
        ad.fullScreenContentDelegate = handler
        var earned = false
        ad.present(from: vc) {
            if !earned {
                earned = true
                onReward()
            }
        }
    }

    #else

    // Stub: no SDK linked.
    private func loadInterstitial() {}
    private func loadRewarded() {}

    func presentInterstitial(onPresented: @escaping () -> Void, completion: @escaping () -> Void) { completion() }
    func presentRewarded(onReward: @escaping () -> Void, onClosed: @escaping () -> Void) { onClosed() }

    #endif

    // MARK: Helpers

    /// Top-most view controller of the foreground window scene (ads present from here, also over sheets).
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        var vc = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
            ?? scene?.windows.first?.rootViewController
        while let presented = vc?.presentedViewController, !presented.isBeingDismissed { vc = presented }
        return vc
    }
}

#if canImport(GoogleMobileAds)
/// Bridges the SDK's full-screen delegate callbacks to two closures; `onFinished` is guaranteed to run once.
@MainActor
private final class FullScreenHandler: NSObject, FullScreenContentDelegate {
    private let onPresented: () -> Void
    private var onFinished: (() -> Void)?

    init(onPresented: @escaping () -> Void, onFinished: @escaping () -> Void) {
        self.onPresented = onPresented
        self.onFinished = onFinished
    }

    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) { onPresented() }
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { finish() }
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) { finish() }

    private func finish() {
        guard let f = onFinished else { return }
        onFinished = nil
        f()
    }
}
#endif
