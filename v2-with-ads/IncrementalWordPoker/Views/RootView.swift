import SwiftUI
import IWPEngine

struct RootView: View {
    @ObservedObject var store: GameStore

    var body: some View {
        VStack(spacing: 0) {
            TopHUD(store: store)
            Group {
                switch store.tab {
                case .play: PlayView(store: store)
                case .shop: ShopView(store: store)
                case .prestige: PrestigeView(store: store)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            BottomTabBar(store: store)
        }
        .overlay(alignment: .top) { ToastView(store: store) }
        .overlay { FloaterOverlay(store: store) }
        .sheet(item: $store.summary, onDismiss: {
            store.setPause("summary", false)
            store.summaryDidDismiss()
        }) { summary in
            RoundSummarySheet(store: store, summary: summary)
                .onAppear { store.setPause("summary", true) }
        }
        .sheet(isPresented: $store.showSettings, onDismiss: { store.setPause("settings", false) }) {
            SettingsView(store: store)
                .onAppear { store.setPause("settings", true) }
        }
    }
}

extension RoundSummary: Identifiable {
    public var id: Int { roundNumber }
}

struct TopHUD: View {
    @ObservedObject var store: GameStore

    var body: some View {
        let progress = store.anteProgress
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text("ANTE \(store.state.ante)")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundColor(Theme.gold)
                    Text(NumberFormat.fmtMult(store.anteMultiplier))
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundColor(Color(hex: 0x1A1203))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Theme.gold))
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(Theme.feltCardBar))
                .overlay(Capsule().stroke(Theme.gold.opacity(0.7), lineWidth: 1))
                Spacer(minLength: 0)
                StatBox(value: NumberFormat.fmt(store.state.points), label: "POINTS")
                StatBox(value: "\(store.state.prestigeChips)", label: "CHIPS", tint: Theme.purple)
                Button { store.showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Theme.textMuted)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.feltCardBar))
                }
                .accessibilityLabel("Settings and stats")
            }
            HStack(spacing: 8) {
                if store.boostRemainingSec > 0 {
                    Text("⚡ ×\(store.ads.config.scoreBoost.multiplier.boostText) \(store.boostRemainingSec / 60):\(String(format: "%02d", store.boostRemainingSec % 60))")
                        .font(.system(size: 10, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundColor(Color(hex: 0x1A1203))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(Theme.green))
                        .accessibilityLabel("Score boost active")
                }
                ProgressBar(fraction: progress.fraction, tint: Theme.gold, height: 7)
                Text(progress.target.map { "\(NumberFormat.fmt(progress.current)) / \(NumberFormat.fmt($0)) to Ante \(store.state.ante + 1)" }
                     ?? "\(NumberFormat.fmt(progress.current)) · top ante")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.textMuted)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .layoutPriority(1)
            }
        }
        .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 8)
    }
}

struct BottomTabBar: View {
    @ObservedObject var store: GameStore

    var body: some View {
        HStack(spacing: 8) {
            tabButton(.play, title: "Play", symbol: "suit.spade.fill", badge: nil)
            tabButton(.shop, title: "Shop", symbol: "star.fill", badge: store.affordableCount > 0 ? store.affordableCount : nil)
            tabButton(.prestige, title: "Prestige", symbol: "diamond.fill", badge: nil)
        }
        .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 4)
        .background(Theme.feltDark.opacity(0.95).ignoresSafeArea(edges: .bottom))
        .overlay(Rectangle().fill(Theme.stroke).frame(height: 1), alignment: .top)
    }

    private func tabButton(_ tab: AppTab, title: String, symbol: String, badge: Int?) -> some View {
        let selected = store.tab == tab
        return Button {
            store.tab = tab
            Haptics.tap()
        } label: {
            VStack(spacing: 2) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: symbol).font(.system(size: 18))
                    if let b = badge {
                        Text("\(b)")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundColor(.black)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(Theme.green))
                            .offset(x: 14, y: -6)
                    }
                }
                Text(title).font(.system(size: 11, weight: .semibold, design: .rounded))
            }
            .foregroundColor(selected ? Theme.gold : Theme.textMuted)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(RoundedRectangle(cornerRadius: 14).fill(selected ? Theme.gold.opacity(0.14) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(selected ? Theme.gold.opacity(0.6) : .clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

struct ToastView: View {
    @ObservedObject var store: GameStore
    var body: some View {
        if let t = store.toast {
            Text(t.text)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Capsule().fill(t.isError ? Color(hex: 0xB3261E) : Color(hex: 0x1F7A4D)))
                .shadow(radius: 6)
                .padding(.top, 70)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(t.id)
        }
    }
}

private extension Double {
    /// 1.5 -> "1.5", 2.0 -> "2"
    var boostText: String { self == rounded() ? String(Int(self)) : String(format: "%.1f", self) }
}
