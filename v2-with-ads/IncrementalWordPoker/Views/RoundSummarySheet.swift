import SwiftUI
import IWPEngine

struct RoundSummarySheet: View {
    @ObservedObject var store: GameStore
    let summary: RoundSummary

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 4) {
                        Text("ROUND \(summary.roundNumber) COMPLETE")
                            .font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundColor(Theme.textMuted)
                        Text("+\(NumberFormat.fmt(summary.roundPoints + store.summaryBonus))")
                            .font(.system(size: 44, weight: .heavy, design: .rounded)).foregroundColor(Theme.gold)
                            .minimumScaleFactor(0.5).lineLimit(1)
                        Text("points this round").font(.system(size: 13, design: .rounded)).foregroundColor(Theme.textMuted)
                        if summary.roundPoints > 0 && summary.roundPoints >= store.state.bestRoundPoints {
                            Text("★ NEW BEST ROUND").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundColor(Theme.green)
                        }
                    }
                    .padding(.top, 20)

                    if summary.anteAdvanced {
                        Text("ANTE \(summary.anteReached) REACHED · ×\(store.config.anteMultiplier(summary.anteReached).formatted1())")
                            .font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundColor(Color(hex: 0x1A1203))
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .background(Capsule().fill(Theme.gold))
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        cell("WORDS", "\(summary.wordsFound)")
                        cell("AUTO WORDS", "\(summary.autoWordsFound)")
                        cell("HANDS CLEARED", "\(summary.handsCleared)")
                        cell("POT BONUSES", "+\(NumberFormat.fmt(summary.clearBonusTotal))")
                        cell("TOTAL POINTS", NumberFormat.fmt(store.state.points))
                        cell("BEST ROUND", NumberFormat.fmt(store.state.bestRoundPoints))
                    }

                    if store.summaryDoubled {
                        Text("▶ 2× AD BOOST  +\(NumberFormat.fmt(store.summaryBonus)) points")
                            .font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundColor(Theme.green)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Capsule().fill(Theme.green.opacity(0.15)))
                    } else if store.canOfferDoubleRoundScore {
                        Button { store.watchAdForDoubleRoundScore() } label: {
                            Label("Watch Ad: 2× Round Score (+\(NumberFormat.fmt(store.doubleRoundScorePreview)))", systemImage: "play.rectangle.fill")
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .foregroundColor(Color(hex: 0x1A1203))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.gold))
                        }
                        .accessibilityLabel("Watch an ad to double this round's score")
                    }

                    if store.affordableCount > 0 {
                        Text("\(store.affordableCount) upgrade\(store.affordableCount == 1 ? "" : "s") affordable in the Shop")
                            .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundColor(Theme.green)
                    }
                }
                .padding(16)
            }

            VStack(spacing: 8) {
                Button { store.closeSummary(.nextRound) } label: { Text("NEXT ROUND") }
                    .buttonStyle(GoldButtonStyle())
                Button { store.closeSummary(.shop) } label: { Text("Open Upgrade Shop") }
                    .buttonStyle(FeltButtonStyle())
                Button { store.closeSummary(.close) } label: { Text("Close") }
                    .buttonStyle(FeltButtonStyle(tint: Theme.textMuted))
            }
            .padding(16)

            BannerAdSlot(ads: store.ads, screen: "roundSummary")
        }
        .background(Theme.feltGradient.ignoresSafeArea())
        .presentationDetents([.large])
    }

    private func cell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundColor(Theme.textMuted)
            Text(value).font(.system(size: 19, weight: .heavy, design: .rounded)).foregroundColor(Theme.textPrimary)
                .minimumScaleFactor(0.6).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .feltPanel(radius: 12)
    }
}

private extension Double {
    func formatted1() -> String {
        self == rounded() ? String(format: "%.1f", self) : String(format: "%.2f", self)
    }
}
