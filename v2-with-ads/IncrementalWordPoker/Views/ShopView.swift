import SwiftUI
import IWPEngine
import IWPAdPolicy

struct ShopView: View {
    @ObservedObject var store: GameStore
    @State private var filter = "All"
    private let filters = ["All", "Scoring", "Round", "Auto", "Color", "More"]

    private func inFilter(_ k: UpgradeKey) -> Bool {
        switch filter {
        case "All": return true
        case "More": return k.category == "Utility" || k.category == "Prestige"
        default: return k.category == filter
        }
    }

    private enum Rank { case buyable, expensive, maxed, locked }

    private func rank(_ k: UpgradeKey) -> Rank {
        let lvl = store.state.upgrades.get(k)
        guard let spec = store.config.spec(k) else { return .locked }
        if lvl >= spec.maxLevel { return .maxed }
        if !store.scoring.isUpgradeUnlocked(k, ante: store.state.ante, prestigeCount: store.state.prestigeCount) { return .locked }
        return store.controller.canBuyUpgrade(k) ? .buyable : .expensive
    }

    private var sorted: [UpgradeKey] {
        let order: [Rank: Int] = [.buyable: 0, .expensive: 1, .maxed: 2, .locked: 3]
        return UpgradeKey.allCases.filter(inFilter).sorted { a, b in
            let ra = order[rank(a)] ?? 9, rb = order[rank(b)] ?? 9
            if ra != rb { return ra < rb }
            let ca = store.scoring.upgradeCost(a, level: store.state.upgrades.get(a)) ?? Int64.max
            let cb = store.scoring.upgradeCost(b, level: store.state.upgrades.get(b)) ?? Int64.max
            return ca < cb
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Upgrade Shop").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundColor(Theme.textPrimary)
                Spacer()
                if store.affordableCount > 0 {
                    Text("\(store.affordableCount) affordable now")
                        .font(.system(size: 12, weight: .bold, design: .rounded)).foregroundColor(Theme.green)
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 8)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(filters, id: \.self) { f in
                        Button { filter = f; Haptics.tap() } label: {
                            Text(f)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundColor(filter == f ? Color(hex: 0x1A1203) : Theme.textMuted)
                                .padding(.horizontal, 14).padding(.vertical, 6)
                                .background(Capsule().fill(filter == f ? Theme.gold : Theme.feltCardBar))
                        }
                    }
                }
                .padding(.horizontal, 14)
            }
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 10) {
                    ScoreBoostCard(store: store)
                    ForEach(sorted, id: \.self) { key in
                        UpgradeRow(store: store, key: key)
                    }
                }
                .padding(.horizontal, 14).padding(.bottom, 12)
            }

            BannerAdSlot(ads: store.ads, screen: "shop")
        }
    }
}

struct UpgradeRow: View {
    @ObservedObject var store: GameStore
    let key: UpgradeKey

    private var level: Int { store.state.upgrades.get(key) }
    private var maxLevel: Int { store.config.spec(key)?.maxLevel ?? 0 }
    private var unlocked: Bool {
        store.scoring.isUpgradeUnlocked(key, ante: store.state.ante, prestigeCount: store.state.prestigeCount)
    }
    private var maxed: Bool { level >= maxLevel }
    private var cost: Int64? { store.scoring.upgradeCost(key, level: level) }
    private var affordable: Bool { store.controller.canBuyUpgrade(key) }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(key.displayName).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundColor(Theme.textPrimary)
                    Text("Lv \(level) / \(maxLevel)")
                        .font(.system(size: 10, weight: .bold, design: .rounded)).foregroundColor(Theme.textMuted)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Theme.feltCardBar))
                }
                Text(effect).font(.system(size: 12, design: .rounded)).foregroundColor(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            actionButton
        }
        .padding(12)
        .feltPanel(highlight: affordable ? Theme.green.opacity(0.7) : nil, radius: 14)
        .opacity(unlocked ? 1 : 0.55)
    }

    @ViewBuilder private var actionButton: some View {
        if maxed {
            Text("MAX").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundColor(Theme.gold)
                .frame(width: 84, height: 40)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.feltCardBar))
        } else if !unlocked {
            Label(store.scoring.unlockRequirementText(key, ante: store.state.ante, prestigeCount: store.state.prestigeCount) ?? "Locked",
                  systemImage: "lock.fill")
                .font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(Theme.textMuted)
                .frame(width: 96, height: 40)
                .background(RoundedRectangle(cornerRadius: 12).stroke(Theme.stroke, style: StrokeStyle(lineWidth: 1, dash: [4])))
        } else {
            Button { store.buy(key) } label: {
                Text("\(NumberFormat.fmt(cost ?? 0)) pts")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundColor(affordable ? Color(hex: 0x04210F) : Theme.textMuted)
                    .minimumScaleFactor(0.7).lineLimit(1)
                    .frame(width: 96, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12).fill(affordable ? Theme.green : Theme.feltCardBar))
            }
            .disabled(!affordable)
            .accessibilityLabel("Buy \(key.displayName)")
        }
    }

    // "current → next" description for each upgrade track.
    private var effect: String {
        let cfg = store.config
        let u = store.state.upgrades
        let n = level
        func up(_ k: UpgradeKey, _ lvl: Int) -> UpgradeLevels { u.with(k, lvl) }
        func x(_ v: Double) -> String { NumberFormat.fmtMult(v) }
        let atMax = maxed
        func pair(_ cur: String, _ next: String, _ suffix: String = "") -> String {
            atMax ? "\(cur)\(suffix)" : "\(cur) → \(next)\(suffix)"
        }
        switch key {
        case .timer:
            let cur = store.scoring.timerSeconds(upgrades: u, ante: store.state.ante)
            let nxt = store.scoring.timerSeconds(upgrades: up(.timer, n + 1), ante: store.state.ante)
            return atMax ? "\(cur)s" : "\(cur)s → \(nxt)s (+\(nxt - cur)s next purchase)"
        case .addL:
            return pair("+\(n)", "+\(n + 1)", " added to every letter")
        case .addLen:
            return pair("+\(n)", "+\(n + 1)", " length bonus per letter")
        case .mulL:
            let s = cfg.scoring.multPerLetterPerLevel
            return "Letter part " + pair(x(1 + s * Double(n)), x(1 + s * Double(n + 1)))
        case .mulLen:
            let s = cfg.scoring.multPerLengthPerLevel
            return "Length part " + pair(x(1 + s * Double(n)), x(1 + s * Double(n + 1)))
        case .hands:
            let cur = store.scoring.handsCount(upgrades: u)
            let nxt = store.scoring.handsCount(upgrades: up(.hands, n + 1))
            return atMax ? "\(cur) hands per round" : "Deal \(cur) → \(nxt) hands per round"
        case .reroll:
            return pair("\(n)", "\(n + 1)", " rerolls per round")
        case .auto1, .auto2, .auto3, .auto4:
            let len = key == .auto1 ? 1 : key == .auto2 ? 2 : key == .auto3 ? 3 : 4
            return pair("\(n)", "\(n + 1)", " best \(len)-letter word\(n + 1 == 1 ? "" : "s") auto-scored per hand")
        case .hint:
            if atMax { return "All 8 hint steps unlocked" }
            if let step = cfg.hints.steps.first(where: { $0.level == n + 1 }) {
                return "Next: \(step.wordLength)-letter word, reveal letter #\(step.letterIndex)"
            }
            return "Unlock next hint step"
        case .pot:
            func pct(_ lvl: Int) -> String {
                let p = cfg.clearBonus.fractionOfHandPoints * (1 + cfg.clearBonus.potUpgradeBonusPerLevel * Double(lvl)) * 100
                return p == p.rounded() ? "+\(Int(p))%" : String(format: "+%.1f%%", p)
            }
            return "Hand clear bonus " + pair(pct(n), pct(n + 1))
        case .flushUp:
            let b = cfg.colorBonuses.flush
            return "Flush " + pair(x(b.base + b.perUpgradeLevel * Double(n)), x(b.base + b.perUpgradeLevel * Double(n + 1)))
        case .altUp:
            let b = cfg.colorBonuses.alternating
            return "Alternating " + pair(x(b.base + b.perUpgradeLevel * Double(n)), x(b.base + b.perUpgradeLevel * Double(n + 1)))
        case .expL, .expN:
            let step = cfg.scoring.softExponentStep, cap = cfg.scoring.softExponentCap
            func e(_ lvl: Int) -> String { String(format: "^%.2f", min(cap, 1 + step * Double(lvl))) }
            return (key == .expL ? "Letter part " : "Length part ") + pair(e(n), e(n + 1)) + " (cap ^\(String(format: "%.2f", cap)))"
        }
    }
}

/// Rewarded "1.5× Score Boost" card (Shop). Hidden when no boost is running and no rewarded ad is ready / online.
struct ScoreBoostCard: View {
    @ObservedObject var store: GameStore

    private var cfg: AdsConfig.ScoreBoost { store.ads.config.scoreBoost }

    var body: some View {
        if store.boostRemainingSec > 0 || store.canOfferScoreBoost {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("⚡ Score Boost ×\(cfg.multiplier == cfg.multiplier.rounded() ? String(Int(cfg.multiplier)) : String(format: "%.1f", cfg.multiplier))")
                        .font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundColor(Theme.textPrimary)
                    if store.boostRemainingSec > 0 {
                        Text("Active — \(store.boostRemainingSec / 60):\(String(format: "%02d", store.boostRemainingSec % 60)) left")
                            .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundColor(Theme.green)
                    } else {
                        Text("Watch a short ad: +\(Int(cfg.durationSec / 60)) min of boosted points")
                            .font(.system(size: 12, design: .rounded)).foregroundColor(Theme.textMuted)
                    }
                    Text("Stacks up to \(Int(cfg.maxStackSec / 60)) min")
                        .font(.system(size: 10, design: .rounded)).foregroundColor(Theme.textMuted)
                }
                Spacer(minLength: 4)
                if store.canOfferScoreBoost {
                    Button { store.watchAdForScoreBoost() } label: {
                        Label("Watch Ad", systemImage: "play.rectangle.fill")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundColor(Color(hex: 0x1A1203))
                            .frame(width: 112, height: 40)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.gold))
                    }
                    .accessibilityLabel("Watch an ad for a score boost")
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.gold.opacity(0.10)))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.gold.opacity(0.7), lineWidth: 1.2))
        }
    }
}
