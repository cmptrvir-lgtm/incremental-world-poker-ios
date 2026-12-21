import SwiftUI
import IWPEngine

struct PrestigeView: View {
    @ObservedObject var store: GameStore
    @State private var confirm = false
    @State private var result: Int64?

    private var s: SaveState { store.state }
    private var canPrestige: Bool { store.controller.canPrestigeNow() }
    private var pending: Int64 { store.controller.pendingPrestigeChips() }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ladder
                runSummary
                cashOut
            }
            .padding(14)
        }
        .alert("Cash out for \(pending) chip\(pending == 1 ? "" : "s")?", isPresented: $confirm) {
            Button("Cash Out", role: .destructive) { result = store.prestige() }
            Button("Keep Playing", role: .cancel) {}
        } message: {
            Text("This resets your points, upgrades, ante and round number. You keep Prestige Chips, exponential unlocks and lifetime records.")
        }
        .alert("Prestiged!", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
            Button("Nice") { result = nil }
        } message: {
            Text("You earned +\(result ?? 0) Prestige Chips. Soft Exponential upgrades are now unlocked in the Shop.")
        }
    }

    private var ladder: some View {
        let targets = store.config.antes.cumulativeTargets
        let mults = store.config.antes.scoreMultiplier
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("ANTE LADDER (\(min(s.ante, targets.count + 1)) / \(targets.count + 1))")
                    .font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundColor(Theme.textMuted)
                Spacer()
                if canPrestige {
                    Text("✓ PRESTIGE UNLOCKED").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(Theme.green)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(targets.indices, id: \.self) { i in
                    let reached = s.lifetimePointsThisRun >= targets[i]
                    VStack(spacing: 2) {
                        Text("\(reached ? "✓ " : "")A\(i + 2)").font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundColor(reached ? Theme.green : Theme.textMuted)
                        Text(NumberFormat.fmt(targets[i])).font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundColor(Theme.textPrimary).minimumScaleFactor(0.6).lineLimit(1)
                        Text(NumberFormat.fmtMult(mults[min(i + 1, mults.count - 1)]))
                            .font(.system(size: 10, design: .rounded)).foregroundColor(Theme.textMuted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(RoundedRectangle(cornerRadius: 10).fill(reached ? Theme.green.opacity(0.12) : Color.black.opacity(0.25)))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(reached ? Theme.green.opacity(0.6) : Theme.stroke, lineWidth: 1))
                }
            }
            Text("Each cell shows the points needed this run to reach that ante and the score multiplier it gives.")
                .font(.system(size: 10, design: .rounded)).foregroundColor(Theme.textMuted)
        }
        .padding(14).feltPanel()
    }

    private var runSummary: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CURRENT RUN SUMMARY").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundColor(Theme.textMuted)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                cell("LIFETIME THIS RUN", "\(NumberFormat.fmt(s.lifetimePointsThisRun)) pts", Theme.gold)
                cell("BEST ROUND", "\(NumberFormat.fmt(s.bestRoundPoints)) pts", Theme.green)
                cell("WORDS FOUND", NumberFormat.fmt(s.totalWordsFound), Theme.textPrimary)
                cell("HANDS CLEARED", NumberFormat.fmt(s.totalHandsCleared), Theme.textPrimary)
            }
        }
        .padding(14).feltPanel()
    }

    private func cell(_ title: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundColor(Theme.textMuted)
            Text(value).font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundColor(tint)
                .minimumScaleFactor(0.6).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.28)))
    }

    private var cashOut: some View {
        let cfg = store.config
        let now = store.scoring.prestigeMultiplier(s.prestigeChips)
        let after = store.scoring.prestigeMultiplier(s.prestigeChips + pending)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("◈ Cash Out Prestige").font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundColor(Theme.gold)
                Spacer()
                Text(canPrestige ? "READY" : "LOCKED")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundColor(canPrestige ? Theme.green : Theme.textMuted)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.3)))
            }
            HStack(alignment: .firstTextBaseline) {
                Text("+\(pending) Chips").font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundColor(Theme.textPrimary)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(NumberFormat.fmtMult(now)) → \(NumberFormat.fmtMult(after))")
                        .font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundColor(Theme.gold)
                    Text("\(s.prestigeChips + pending) total chips (+\(Int(cfg.prestige.bonusPerChip * 100))% each)")
                        .font(.system(size: 10, design: .rounded)).foregroundColor(Theme.textMuted)
                }
            }
            Text("chips = floor(√(lifetime points this run / 100M))")
                .font(.system(size: 11, design: .monospaced)).foregroundColor(Theme.textMuted)
            if cfg.prestige.unlocksExponential && s.prestigeCount == 0 {
                Text("★ First prestige unlocks Soft Exponential upgrades (Letter & Length up to ^\(String(format: "%.2f", cfg.scoring.softExponentCap)))")
                    .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundColor(Theme.gold)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.gold.opacity(0.10)))
            }
            Text("Resets points, upgrades, ante and round to 1. Keeps all Prestige Chips, exponential unlocks and lifetime records.")
                .font(.system(size: 12, design: .rounded)).foregroundColor(Theme.textMuted)
            if !canPrestige {
                Text("Reach Ante \(cfg.prestige.unlockAfterAnte + 1) (\(NumberFormat.fmt(cfg.antes.cumulativeTargets.last ?? 0)) pts in one run) to cash out.")
                    .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundColor(Theme.textPrimary)
            }
            Button { confirm = true } label: { Text(canPrestige ? "CASH OUT FOR +\(pending) CHIPS" : "NOT YET AVAILABLE") }
                .buttonStyle(GoldButtonStyle(enabled: canPrestige))
                .disabled(!canPrestige)
            Button { store.tab = .play } label: { Text("Keep Playing Current Run") }
                .buttonStyle(FeltButtonStyle())
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18).fill(LinearGradient(colors: [Color(hex: 0x2A2148), Color(hex: 0x16122B)], startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.gold.opacity(0.7), lineWidth: 1.5))
    }
}
