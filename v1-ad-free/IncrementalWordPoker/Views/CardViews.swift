import SwiftUI
import IWPEngine

/// One playing card: cream face, red/black letter, suit pip, letter value, optional selection badge.
struct CardView: View {
    let card: Card
    let width: CGFloat
    var value: Int = 0
    var selectedOrder: Int? = nil
    var dimmed = false
    /// Colour to draw (the engine's best colour assignment can differ from the dealt copy).
    var colorOverride: CardColor? = nil

    private var color: CardColor { colorOverride ?? card.color }
    private var height: CGFloat { width * 1.32 }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: width * 0.14)
                .fill(Theme.cardFace)
            VStack(spacing: 0) {
                HStack {
                    Text(color == .red ? "♦" : "♠")
                        .font(.system(size: width * 0.24, weight: .bold))
                        .foregroundColor(Theme.suitColor(color))
                    Spacer()
                }
                Spacer(minLength: 0)
            }
            .padding(width * 0.08)
            Text(String(card.letter))
                .font(.system(size: width * 0.62, weight: .heavy, design: .rounded))
                .foregroundColor(Theme.suitColor(color))
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Text("\(value)")
                        .font(.system(size: width * 0.2, weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.suitColor(color).opacity(0.75))
                }
            }
            .padding(width * 0.08)
            if let order = selectedOrder {
                VStack {
                    HStack {
                        Spacer()
                        Text("\(order)")
                            .font(.system(size: max(9, width * 0.22), weight: .heavy, design: .rounded))
                            .foregroundColor(Color(hex: 0x1A1203))
                            .frame(width: max(14, width * 0.3), height: max(14, width * 0.3))
                            .background(Circle().fill(Theme.gold))
                    }
                    Spacer()
                }
                .padding(2)
            }
        }
        .frame(width: width, height: height)
        .overlay(
            RoundedRectangle(cornerRadius: width * 0.14)
                .stroke(selectedOrder != nil ? Theme.gold : Color.black.opacity(0.25),
                        lineWidth: selectedOrder != nil ? 2.5 : 1)
        )
        .shadow(color: selectedOrder != nil ? Theme.gold.opacity(0.6) : .black.opacity(0.35),
                radius: selectedOrder != nil ? 6 : 2, y: 1)
        .opacity(dimmed ? 0.55 : 1)
        .offset(y: selectedOrder != nil ? -3 : 0)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: selectedOrder)
        .accessibilityLabel("\(String(card.letter)) \(color == .red ? "red" : "black")")
    }
}

/// Small read-only letter tile used in the word preview strip and found-words rows.
struct MiniLetter: View {
    let letter: Character
    let color: CardColor
    var width: CGFloat = 26
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5).fill(Theme.cardFace)
            Text(String(letter))
                .font(.system(size: width * 0.62, weight: .heavy, design: .rounded))
                .foregroundColor(Theme.suitColor(color))
            VStack { Spacer(); Text(color == .red ? "♦" : "♠").font(.system(size: width * 0.26)).foregroundColor(Theme.suitColor(color)) }
                .padding(.bottom, 1)
        }
        .frame(width: width, height: width * 1.25)
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.gold.opacity(0.8), lineWidth: 1))
    }
}

/// Floating score / bonus badges (FLUSH, ALT, PAIR, +score) that drift up and fade.
struct FloaterOverlay: View {
    @ObservedObject var store: GameStore
    var body: some View {
        ZStack {
            ForEach(store.floaters) { f in
                FloaterView(floater: f)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct FloaterView: View {
    let floater: Floater
    @State private var animate = false
    var body: some View {
        Text(floater.text)
            .font(.system(size: floater.kind == .score ? 28 : 15, weight: .heavy, design: .rounded))
            .foregroundColor(floater.kind == .score ? Theme.green : .white)
            .padding(.horizontal, floater.kind == .score ? 0 : 10)
            .padding(.vertical, floater.kind == .score ? 0 : 4)
            .background(
                Group {
                    if floater.kind == .tag { Capsule().fill(Theme.tagColor(floater.text)) }
                    else if floater.kind == .pot { Capsule().fill(Theme.goldDeep) }
                    else if floater.kind == .auto { Capsule().fill(Theme.purple.opacity(0.85)) }
                }
            )
            .shadow(color: .black.opacity(0.6), radius: 3)
            .offset(x: floater.xOffset, y: animate ? floater.endY : floater.startY)
            .opacity(animate ? 0 : 1)
            .scaleEffect(animate ? 1.15 : 0.8)
            .onAppear { withAnimation(.easeOut(duration: 1.3)) { animate = true } }
    }
}

