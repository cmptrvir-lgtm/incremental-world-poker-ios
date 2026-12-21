import SwiftUI
import UIKit
import IWPEngine

/// Dark emerald felt + gold poker palette (same values as the Android/Windows builds).
enum Theme {
    static let feltDark = Color(hex: 0x0D1F18)
    static let feltSurface = Color(hex: 0x142B22)
    static let feltCardBar = Color(hex: 0x1B382C)
    static let feltTop = Color(hex: 0x174432)
    static let feltBottom = Color(hex: 0x0A1B14)
    static let gold = Color(hex: 0xF4C44E)
    static let goldDeep = Color(hex: 0xD9A62E)
    static let cardRed = Color(hex: 0xD32F2F)
    static let cardBlack = Color(hex: 0x1A1E26)
    static let cardFace = Color(hex: 0xFFFDF8)
    static let green = Color(hex: 0x3DDC84)
    static let cyan = Color(hex: 0x38BDF8)
    static let purple = Color(hex: 0xA78BFA)
    static let textPrimary = Color(hex: 0xF2F5F3)
    static let textMuted = Color(hex: 0x9DB3A8)
    static let stroke = Color.white.opacity(0.10)

    static var feltGradient: LinearGradient {
        LinearGradient(colors: [feltTop, feltDark, feltBottom], startPoint: .top, endPoint: .bottom)
    }

    static func suitColor(_ c: CardColor) -> Color { c == .red ? cardRed : cardBlack }

    static func tagColor(_ tag: String) -> Color {
        switch tag.uppercased() {
        case "FLUSH": return cardRed
        case "ALTERNATING", "ALT": return Color(hex: 0x2D6CDF)
        case "PAIR": return Color(hex: 0x8E44AD)
        default: return goldDeep
        }
    }

    static func tagLabel(_ tag: String) -> String { tag == "Alternating" ? "ALT" : tag.uppercased() }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

struct FeltPanel: ViewModifier {
    var highlight: Color? = nil
    var radius: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius).fill(Theme.feltSurface.opacity(0.92)))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(highlight ?? Theme.stroke, lineWidth: highlight == nil ? 1 : 1.5))
    }
}

extension View {
    func feltPanel(highlight: Color? = nil, radius: CGFloat = 16) -> some View {
        modifier(FeltPanel(highlight: highlight, radius: radius))
    }
}

struct GoldButtonStyle: ButtonStyle {
    var enabled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .heavy, design: .rounded))
            .foregroundColor(enabled ? Color(hex: 0x1A1203) : Theme.textMuted)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(enabled
                          ? LinearGradient(colors: [Theme.gold, Theme.goldDeep], startPoint: .top, endPoint: .bottom)
                          : LinearGradient(colors: [Theme.feltCardBar, Theme.feltCardBar], startPoint: .top, endPoint: .bottom))
            )
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct FeltButtonStyle: ButtonStyle {
    var tint: Color = Theme.textPrimary
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundColor(tint)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.feltCardBar))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.stroke, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct TagChip: View {
    let tag: String
    var body: some View {
        Text(Theme.tagLabel(tag))
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .foregroundColor(.white)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(Theme.tagColor(tag)))
    }
}

struct StatBox: View {
    let value: String
    let label: String
    var tint: Color = Theme.gold
    var body: some View {
        VStack(spacing: 1) {
            Text(value).font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundColor(tint)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text(label).font(.system(size: 9, weight: .bold, design: .rounded)).foregroundColor(Theme.textMuted)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .frame(minWidth: 70)
        .feltPanel(radius: 12)
    }
}

struct ProgressBar: View {
    let fraction: Double
    var tint: Color = Theme.gold
    var height: CGFloat = 8
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.45))
                Capsule().fill(LinearGradient(colors: [tint, tint.opacity(0.7)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, min(1, fraction)) * geo.size.width)
            }
        }
        .frame(height: height)
    }
}

/// Haptic feedback. Safe to call from anywhere: the UIKit generators are created on the main actor.
enum Haptics {
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "iwp.haptics") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "iwp.haptics") }
    }

    static func tap() { impact(.light) }
    static func bump() { impact(.medium) }
    static func success() { notify(.success) }
    static func error() { notify(.error) }

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard enabled else { return }
        Task { @MainActor in UIImpactFeedbackGenerator(style: style).impactOccurred() }
    }

    private static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard enabled else { return }
        Task { @MainActor in UINotificationFeedbackGenerator().notificationOccurred(type) }
    }
}
