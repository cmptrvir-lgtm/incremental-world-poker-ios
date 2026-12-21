import SwiftUI
import IWPEngine

struct PlayView: View {
    @ObservedObject var store: GameStore
    var body: some View {
        if store.isRoundActive {
            ActiveRoundView(store: store)
        } else {
            IdleRoundView(store: store)
        }
    }
}

// MARK: - Between rounds

struct IdleRoundView: View {
    @ObservedObject var store: GameStore

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 6) {
                    Text("♠ ♦ ♠ ♦")
                        .font(.system(size: 22)).foregroundColor(Theme.gold.opacity(0.8))
                    Text("ROUND \(store.state.roundNumber)")
                        .font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundColor(Theme.textPrimary)
                    Text("Make as many words as you can before the clock runs out.")
                        .font(.system(size: 13, design: .rounded)).foregroundColor(Theme.textMuted)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 10)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    infoTile("Hands", "\(store.handsPerRound)", "dealt per round")
                    infoTile("Timer", "\(store.nextRoundSeconds)s", "ante bonus +\(store.config.round.anteBonusSecPerAnte * (store.state.ante - 1))s")
                    infoTile("Rerolls", "\(store.state.upgrades.get(.reroll))", "per round")
                    infoTile("Auto words", autoText, "scored for you each deal")
                    infoTile("Pot bonus", "+\(percent(store.scoring.clearBonusPercent(upgrades: store.state.upgrades)))", "on clearing a hand")
                    infoTile("Hints", store.state.upgrades.get(.hint) == 0 ? "Locked" : "Lv \(store.state.upgrades.get(.hint))", "buy in Shop")
                }

                Button { store.startRound() } label: { Text("START ROUND \(store.state.roundNumber)") }
                    .buttonStyle(GoldButtonStyle())

                if store.state.bestRoundPoints > 0 {
                    Text("Best round: \(NumberFormat.fmt(store.state.bestRoundPoints)) pts")
                        .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundColor(Theme.textMuted)
                }
                if store.affordableCount > 0 {
                    Button { store.tab = .shop } label: {
                        Text("\(store.affordableCount) upgrade\(store.affordableCount == 1 ? "" : "s") affordable → open Shop")
                    }
                    .buttonStyle(FeltButtonStyle(tint: Theme.green))
                }
            }
            .padding(14)
        }
    }

    private var autoText: String {
        let u = store.state.upgrades
        let parts = [(1, u.get(.auto1)), (2, u.get(.auto2)), (3, u.get(.auto3)), (4, u.get(.auto4))]
            .filter { $0.1 > 0 }.map { "\($0.1)×\($0.0)L" }
        return parts.isEmpty ? "None" : parts.joined(separator: " ")
    }

    private func percent(_ v: Double) -> String {
        v == v.rounded() ? "\(Int(v))%" : String(format: "%.1f%%", v)
    }

    private func infoTile(_ title: String, _ value: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.system(size: 10, weight: .bold, design: .rounded)).foregroundColor(Theme.textMuted)
            Text(value).font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundColor(Theme.gold)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text(sub).font(.system(size: 10, design: .rounded)).foregroundColor(Theme.textMuted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .feltPanel()
    }
}

// MARK: - Active round

struct ActiveRoundView: View {
    @ObservedObject var store: GameStore

    var body: some View {
        VStack(spacing: 8) {
            RoundBar(store: store)
            if store.hintsVisible, !store.hintsForActive.isEmpty {
                HintsBar(store: store)
            }
            Group {
                if store.hands.count <= 1 {
                    SingleHandView(store: store)
                } else {
                    MultiHandView(store: store)
                }
            }
            .frame(maxHeight: .infinity)
            WordBuilderBar(store: store)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
        .overlay {
            if store.isPaused {
                ZStack {
                    Color.black.opacity(0.55)
                    Text("PAUSED").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundColor(Theme.gold)
                }
                .ignoresSafeArea()
            }
        }
    }
}

struct RoundBar: View {
    @ObservedObject var store: GameStore

    private var fraction: Double { store.totalSec > 0 ? store.remainingSec / store.totalSec : 0 }
    private var timeColor: Color { fraction > 0.5 ? Theme.green : (fraction > 0.2 ? Theme.gold : Color(hex: 0xFF5A4E)) }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text("ROUND \(store.state.roundNumber)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundColor(Theme.textPrimary)
                ProgressBar(fraction: fraction, tint: timeColor, height: 10)
                Text(String(format: "%.1fs", store.remainingSec))
                    .font(.system(size: 16, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundColor(timeColor)
                    .frame(width: 58, alignment: .trailing)
            }
            HStack(spacing: 8) {
                Text("+\(NumberFormat.fmt(store.roundPoints)) pts this round")
                    .font(.system(size: 12, weight: .bold, design: .rounded)).foregroundColor(Theme.green)
                Spacer()
                Label("\(store.rerollsRemaining)", systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(store.rerollsRemaining > 0 ? Theme.textPrimary : Theme.textMuted)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(Theme.feltCardBar))
                    .accessibilityLabel("\(store.rerollsRemaining) rerolls left")
                if store.canOfferBonusReroll {
                    Button { store.watchAdForBonusReroll() } label: {
                        Label("+1 Reroll", systemImage: "play.rectangle.fill")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundColor(Color(hex: 0x1A1203))
                            .padding(.horizontal, 9).padding(.vertical, 3)
                            .background(Capsule().fill(Theme.gold))
                    }
                    .accessibilityLabel("Watch an ad for one extra hand reroll")
                }
                Button { store.endRoundEarly() } label: {
                    Text("End")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(Theme.textMuted)
                        .padding(.horizontal, 10).padding(.vertical, 3)
                        .background(Capsule().fill(Theme.feltCardBar))
                }
            }
        }
        .padding(10)
        .feltPanel()
    }
}

struct HintsBar: View {
    @ObservedObject var store: GameStore
    var body: some View {
        HStack(spacing: 6) {
            Text("HINTS Lv \(store.state.upgrades.get(.hint)):")
                .font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(Theme.cyan)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(store.hintsForActive.enumerated()), id: \.offset) { _, h in
                        Text("\(h.targetLength)-L: \(h.pattern)" + (h.isFallback ? " ★" : ""))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundColor(Theme.textPrimary)
                    }
                }
            }
            Button("Hide") { store.hintsVisible = false }
                .font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(Theme.textMuted)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.cyan.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.cyan.opacity(0.5), lineWidth: 1))
    }
}

// MARK: - 1 hand: large cards + found words

struct SingleHandView: View {
    @ObservedObject var store: GameStore

    var body: some View {
        GeometryReader { geo in
            let spacing: CGFloat = 8
            let cw = min(78, floor((geo.size.width - spacing * 3) / 4))
            ScrollView {
                VStack(spacing: 10) {
                    if let hand = store.hands.first {
                        let cols = Array(repeating: GridItem(.fixed(cw), spacing: spacing), count: 4)
                        LazyVGrid(columns: cols, spacing: spacing) {
                            ForEach(hand.cards.indices, id: \.self) { i in
                                CardView(card: hand.cards[i], width: cw,
                                         value: store.config.letterValue(hand.cards[i].letter),
                                         selectedOrder: store.selection.firstIndex(of: i).map { $0 + 1 })
                                    .onTapGesture { store.tapCard(hand: 0, card: i) }
                            }
                        }
                        .id(hand.dealID)
                        .transition(.opacity)
                        .frame(maxWidth: .infinity)

                        HStack(spacing: 8) {
                            Button { store.reroll(hand: 0) } label: {
                                Label("Reroll Hand (\(store.rerollsRemaining) left)", systemImage: "arrow.triangle.2.circlepath")
                            }
                            .buttonStyle(FeltButtonStyle())
                            .disabled(store.rerollsRemaining == 0)
                            .opacity(store.rerollsRemaining == 0 ? 0.5 : 1)
                            hintButton
                        }

                        FoundWordsList(hand: hand, potPercent: store.scoring.clearBonusPercent(upgrades: store.state.upgrades))
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder private var hintButton: some View {
        if store.state.upgrades.get(.hint) > 0 {
            Button { store.hintsVisible.toggle() } label: {
                Label(store.hintsVisible ? "Hints On" : "Hints Off", systemImage: "lightbulb.fill")
            }
            .buttonStyle(FeltButtonStyle(tint: Theme.cyan))
        }
    }
}

struct FoundWordsList: View {
    let hand: HandState
    let potPercent: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("FOUND WORDS (\(hand.foundWords.count) / \(hand.validWords.count))")
                    .font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(Theme.textMuted)
                Spacer()
                Text("Clear Pot: +\(Int(potPercent.rounded()))%")
                    .font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(Theme.gold)
            }
            if let banner = hand.lastClearBanner {
                Text(banner).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundColor(Theme.gold)
            }
            if hand.foundWords.isEmpty {
                Text("No words yet — tap cards and submit.").font(.system(size: 12, design: .rounded)).foregroundColor(Theme.textMuted)
            } else {
                FlowLayout(spacing: 6) {
                    ForEach(hand.foundWords, id: \.word) { e in
                        HStack(spacing: 4) {
                            Text(e.word).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(Theme.textPrimary)
                            if e.isAuto {
                                Text("AUTO").font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundColor(.white)
                                    .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(Theme.purple.opacity(0.8)))
                            }
                            ForEach(e.tags, id: \.self) { TagChip(tag: $0) }
                            Text("+\(NumberFormat.fmt(e.score))").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundColor(Theme.green)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.feltCardBar))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .feltPanel()
    }
}

// MARK: - 2-8 hands: compact 7-card strips

struct MultiHandView: View {
    @ObservedObject var store: GameStore

    var body: some View {
        GeometryReader { geo in
            let labelW: CGFloat = 50
            let gap: CGFloat = 3
            let inner = geo.size.width - labelW - 8 - 12 - gap * 6
            let cw = max(28, min(52, floor(inner / 7)))
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(store.hands.indices, id: \.self) { h in
                        HandStrip(store: store, handIndex: h, cardWidth: cw, labelWidth: labelW, gap: gap)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}

struct HandStrip: View {
    @ObservedObject var store: GameStore
    let handIndex: Int
    let cardWidth: CGFloat
    let labelWidth: CGFloat
    let gap: CGFloat

    var body: some View {
        if store.hands.indices.contains(handIndex) {
            strip(store.hands[handIndex])
        }
    }

    @ViewBuilder
    private func strip(_ hand: HandState) -> some View {
        let isActive = store.activeHandIndex == handIndex
        let accent: Color? = isActive ? Theme.gold : (hand.isNearClear ? Theme.green : nil)
        HStack(spacing: 8) {
            VStack(spacing: 3) {
                Text("H\(handIndex + 1)")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundColor(isActive ? Theme.gold : Theme.textPrimary)
                Text("\(hand.foundWords.count)/\(hand.validWords.count)")
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(hand.isNearClear ? Theme.green : Theme.textMuted)
                    .minimumScaleFactor(0.7).lineLimit(1)
                Button { store.reroll(hand: handIndex) } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(store.rerollsRemaining > 0 ? Theme.textPrimary : Theme.textMuted.opacity(0.5))
                        .frame(width: 28, height: 22)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.feltCardBar))
                }
                .buttonStyle(.plain)
                .disabled(store.rerollsRemaining == 0)
                .accessibilityLabel("Reroll hand \(handIndex + 1)")
            }
            .frame(width: labelWidth)
            .contentShape(Rectangle())
            .onTapGesture { store.selectHand(handIndex) }

            HStack(spacing: gap) {
                ForEach(hand.cards.indices, id: \.self) { i in
                    CardView(card: hand.cards[i], width: cardWidth,
                             value: store.config.letterValue(hand.cards[i].letter),
                             selectedOrder: isActive ? store.selection.firstIndex(of: i).map { $0 + 1 } : nil)
                        .onTapGesture { store.tapCard(hand: handIndex, card: i) }
                }
            }
            .id(hand.dealID)
        }
        .padding(.horizontal, 6).padding(.vertical, 5)
        .feltPanel(highlight: accent, radius: 12)
    }
}

// MARK: - Word builder

struct WordBuilderBar: View {
    @ObservedObject var store: GameStore
    @FocusState private var keyboardFocused: Bool

    private var statusText: (String, Color)? {
        switch store.previewStatus {
        case .alreadyFound: return ("Already found", Theme.gold)
        case .notWord: return ("Not a word", Color(hex: 0xFF7A70))
        default: return nil
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                if store.selection.isEmpty {
                    Text(store.keyboardMode ? "Type a word…" : "Tap cards to build a word")
                        .font(.system(size: 13, design: .rounded)).foregroundColor(Theme.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 3) {
                        ForEach(Array(store.previewTiles.enumerated()), id: \.offset) { _, t in
                            MiniLetter(letter: t.letter, color: t.color, width: store.selection.count > 6 ? 24 : 28)
                        }
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 3) {
                        if let r = store.previewResult {
                            HStack(spacing: 4) {
                                ForEach(r.colorBonus.tags, id: \.self) { TagChip(tag: $0) }
                                if r.colorBonus.multiplier > 1 {
                                    Text(NumberFormat.fmtMult(r.colorBonus.multiplier))
                                        .font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(Theme.gold)
                                }
                            }
                            Text("+\(NumberFormat.fmt(r.score)) pts")
                                .font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundColor(Theme.green)
                        } else if let (text, color) = statusText {
                            Text(text).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(color)
                        }
                    }
                }
            }
            .frame(minHeight: 40)

            if store.keyboardMode {
                TextField("Type letters from your hand", text: Binding(get: { store.typedText }, set: { store.setTyped($0) }))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled(true)
                    .keyboardType(.asciiCapable)
                    .submitLabel(.go)
                    .focused($keyboardFocused)
                    .onSubmit { store.submit(); keyboardFocused = true }
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.textPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))
            }

            HStack(spacing: 8) {
                Button { store.clearSelection() } label: { Text("Clear") }
                    .buttonStyle(FeltButtonStyle()).frame(width: 66)
                Button { store.backspace() } label: { Image(systemName: "delete.left") }
                    .buttonStyle(FeltButtonStyle()).frame(width: 50)
                Button { store.submit() } label: { Text("SUBMIT WORD") }
                    .buttonStyle(GoldButtonStyle(enabled: !store.selection.isEmpty))
                    .disabled(store.selection.isEmpty)
                Button { store.keyboardMode.toggle() } label: { Image(systemName: store.keyboardMode ? "keyboard.chevron.compact.down" : "keyboard") }
                    .buttonStyle(FeltButtonStyle(tint: store.keyboardMode ? Theme.gold : Theme.textPrimary)).frame(width: 46)
                    .accessibilityLabel("Toggle keyboard entry")
                if store.hands.count > 1 {
                    Button { store.showWords = true } label: { Image(systemName: "list.bullet") }
                        .buttonStyle(FeltButtonStyle()).frame(width: 46)
                        .accessibilityLabel("Found words")
                }
            }
        }
        .padding(10)
        .feltPanel(highlight: Theme.gold.opacity(0.35))
        .onChange(of: store.keyboardMode) { on in keyboardFocused = on }
        .sheet(isPresented: $store.showWords) { FoundWordsSheet(store: store) }
    }
}

struct FoundWordsSheet: View {
    @ObservedObject var store: GameStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if let hand = store.activeHand {
                        FoundWordsList(hand: hand, potPercent: store.scoring.clearBonusPercent(upgrades: store.state.upgrades))
                    }
                    if !store.hintsForActive.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("HINTS").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(Theme.cyan)
                            ForEach(Array(store.hintsForActive.enumerated()), id: \.offset) { _, h in
                                Text("\(h.targetLength)-L: \(h.pattern)").font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .foregroundColor(Theme.textPrimary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12).feltPanel()
                    }
                }
                .padding()
            }
            .background(Theme.feltGradient.ignoresSafeArea())
            .navigationTitle("Hand \(store.activeHandIndex + 1)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
