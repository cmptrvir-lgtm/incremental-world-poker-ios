import SwiftUI
import IWPEngine

struct SettingsView: View {
    @ObservedObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("iwp.haptics") private var haptics = true
    @State private var confirmReset = false

    private var s: SaveState { store.state }

    var body: some View {
        NavigationStack {
            List {
                Section("Stats") {
                    row("Ante", "\(s.ante)  (\(NumberFormat.fmtMult(store.anteMultiplier)))")
                    row("Round", "\(s.roundNumber)")
                    row("Points", NumberFormat.fmt(s.points))
                    row("Lifetime points (this run)", NumberFormat.fmt(s.lifetimePointsThisRun))
                    row("Lifetime points (all runs)", NumberFormat.fmt(s.totalLifetimePoints))
                    row("Best round", NumberFormat.fmt(s.bestRoundPoints))
                    row("Words found", NumberFormat.fmt(s.totalWordsFound))
                    row("Hands cleared", NumberFormat.fmt(s.totalHandsCleared))
                    row("Prestige chips", "\(s.prestigeChips)  (\(NumberFormat.fmtMult(store.prestigeMultiplier)))")
                    row("Prestiges", "\(s.prestigeCount)")
                }
                .listRowBackground(Theme.feltSurface)

                Section("Settings") {
                    Toggle("Haptics", isOn: $haptics)
                    Toggle("Show hints bar", isOn: $store.hintsVisible)
                    Toggle("Keyboard word entry", isOn: $store.keyboardMode)
                }
                .listRowBackground(Theme.feltSurface)
                .tint(Theme.gold)

                Section("About") {
                    row("Balance version", store.config.version)
                    row("Dictionary", "\(NumberFormat.fmt(Int64(store.controller.dictionary.totalWordCount))) words")
                    row("App", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                }
                .listRowBackground(Theme.feltSurface)

                Section {
                    Button("Reset all progress…", role: .destructive) { confirmReset = true }
                } footer: {
                    Text("Deletes points, upgrades, prestige chips and records on this device.")
                }
                .listRowBackground(Theme.feltSurface)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.feltGradient.ignoresSafeArea())
            .navigationTitle("Settings & Stats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .alert("Reset all progress?", isPresented: $confirmReset) {
                Button("Reset", role: .destructive) { store.resetAll(); dismiss() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This cannot be undone.")
            }
        }
        .tint(Theme.gold)
        .preferredColorScheme(.dark)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundColor(Theme.textPrimary)
            Spacer()
            Text(value).foregroundColor(Theme.textMuted).monospacedDigit()
        }
    }
}
