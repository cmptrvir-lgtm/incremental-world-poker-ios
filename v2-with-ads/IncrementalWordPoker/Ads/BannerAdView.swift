import SwiftUI
import UIKit
import IWPAdPolicy
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

/// Bottom banner for the Shop and Round Summary screens. It takes no space until an ad has actually loaded,
/// and is absent offline, when the SDK is not linked, or when the placement is disabled.
struct BannerAdSlot: View {
    @ObservedObject var ads: AdsCoordinator
    let screen: String
    @State private var loaded = false

    var body: some View {
        if ads.shouldShowBanner(screen: screen) {
            BannerAdRepresentable(unitID: ads.config.activeIds.bannerUnitId) { ok in loaded = ok }
                .frame(width: 320, height: loaded ? 50 : 0)
                .frame(maxWidth: .infinity)
                .padding(.vertical, loaded ? 4 : 0)
                .animation(.easeInOut(duration: 0.2), value: loaded)
        }
    }
}

#if canImport(GoogleMobileAds)

struct BannerAdRepresentable: UIViewRepresentable {
    let unitID: String
    let onResult: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onResult: onResult) }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)   // 320×50
        banner.adUnitID = unitID
        banner.rootViewController = AdManager.topViewController()
        banner.delegate = context.coordinator
        banner.load(Request())
        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, BannerViewDelegate {
        let onResult: (Bool) -> Void
        init(onResult: @escaping (Bool) -> Void) { self.onResult = onResult }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) { onResult(true) }
        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) { onResult(false) }
    }
}

#else

/// Stub used when the Google Mobile Ads package is not linked (tests, previews).
struct BannerAdRepresentable: View {
    let unitID: String
    let onResult: (Bool) -> Void
    var body: some View { Color.clear.frame(width: 0, height: 0).onAppear { onResult(false) } }
}

#endif
