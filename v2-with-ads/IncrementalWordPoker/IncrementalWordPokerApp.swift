import SwiftUI
import IWPEngine
import IWPAdPolicy

@main
struct IncrementalWordPokerApp: App {
    @StateObject private var boot = AppBootstrap()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack {
                Theme.feltGradient.ignoresSafeArea()
                if let store = boot.store {
                    RootView(store: store)
                        .transition(.opacity)
                } else if let err = boot.error {
                    VStack(spacing: 12) {
                        Text("Could not load game data").font(.headline).foregroundColor(Theme.gold)
                        Text(err).font(.footnote).foregroundColor(Theme.textMuted).multilineTextAlignment(.center)
                    }.padding()
                } else {
                    VStack(spacing: 14) {
                        Text("♠ ♦").font(.system(size: 44)).foregroundColor(Theme.gold)
                        Text("Shuffling the deck…").font(.system(.headline, design: .rounded)).foregroundColor(Theme.textPrimary)
                        ProgressView().tint(Theme.gold)
                    }
                }
            }
            .preferredColorScheme(.dark)
            .task { await boot.load() }
            .onChange(of: scenePhase) { phase in
                guard let store = boot.store else { return }
                store.setPause("scene", phase != .active)
                if phase != .active { store.save() }
                // App Tracking Transparency prompt, then the AdMob SDK start (only does anything once).
                if phase == .active { Task { await store.ads.start() } }
            }
        }
    }
}

/// Loads balance.json and the 170k-word dictionary off the main thread, then builds the store.
@MainActor
final class AppBootstrap: ObservableObject {
    @Published var store: GameStore?
    @Published var error: String?

    func load() async {
        guard store == nil else { return }
        do {
            guard let balanceURL = Bundle.main.url(forResource: "balance", withExtension: "json"),
                  let wordsURL = Bundle.main.url(forResource: "wordlist", withExtension: "txt") else {
                error = "balance.json / wordlist.txt are missing from the app bundle."
                return
            }
            let (config, dict, adsConfig) = try await Task.detached(priority: .userInitiated) { () -> (BalanceConfig, WordDictionary, AdsConfig?) in
                let data = try Data(contentsOf: balanceURL)
                let config = try BalanceConfig.parse(data: data)
                let dict = try WordDictionary.load(url: wordsURL, extraWords: config.dictionary.extraOneLetterWords)
                return (config, dict, AdsConfig.parse(balanceJSON: data))
            }.value
            let ads = AdsCoordinator(config: adsConfig)
            withAnimation { store = GameStore(config: config, dictionary: dict, ads: ads) }
        } catch {
            self.error = String(describing: error)
        }
    }
}
