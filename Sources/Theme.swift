import SwiftUI

extension Color {
    init(hex: UInt32, _ a: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255, opacity: a)
    }
}

/// Tokens copied from dibaw.com's light theme.
enum Theme {
    static let background = Color(hex: 0xF5F8F5)
    static let card = Color.white
    static let ink = Color(hex: 0x0B1F16)
    static let muted = Color(hex: 0x51635A)
    static let secondary = Color(hex: 0xE9EFEA)
    static let hairline = Color(hex: 0x0B1F16, 0.10)
    static let lime = Color(hex: 0xC6F24E)
    static let onLime = Color(hex: 0x0B2010)
    static let green = Color(hex: 0x5FB87A)
    static let leaf = Color(hex: 0x3A7411)
    static let red = Color(hex: 0xC62A2F)

    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.78)
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.86)
}

/// The hero gradient: lime from the left, emerald from the bottom right.
struct MeshBackground: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                LinearGradient(colors: [Color(hex: 0xF3FAF4), Color(hex: 0xE1F3E6)], startPoint: .top, endPoint: .bottom)
                Ellipse()
                    .fill(EllipticalGradient(colors: [Color(hex: 0x2EBE7A, 0.50), Color(hex: 0x60D096, 0.26), Color(hex: 0x60D096, 0)]))
                    .frame(width: w * 1.7, height: h * 1.8)
                    .position(x: w, y: h * 0.9)
                Ellipse()
                    .fill(EllipticalGradient(colors: [Color(hex: 0xC6F24E, 0.42), Color(hex: 0xC6F24E, 0)]))
                    .frame(width: w * 1.0, height: h * 1.2)
                    .position(x: w * 0.02, y: h * 0.6)
            }
        }
    }
}

struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.94
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(Theme.snappy, value: configuration.isPressed)
    }
}

struct LimePill: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.onLime)
            .padding(.horizontal, 18)
            .frame(height: 34)
            .background(Capsule().fill(Theme.lime))
            .shadow(color: Theme.lime.opacity(0.55), radius: 8, y: 3)
    }
}

extension View {
    func limePill() -> some View { modifier(LimePill()) }
    func cardSurface(_ radius: CGFloat) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline))
    }
}

extension String {
    /// True when the first letter is Arabic, so the line should read right to left.
    var isArabic: Bool {
        guard let first = unicodeScalars.first(where: { $0.properties.isAlphabetic }) else { return false }
        return (0x0600...0x06FF).contains(first.value) || (0x0750...0x077F).contains(first.value)
            || (0xFB50...0xFEFF).contains(first.value)
    }
}

enum Format {
    static func clock(_ seconds: Double) -> String {
        let s = Int(seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%02d:%02d", s / 60, s % 60)
    }
    static func duration(_ seconds: Double) -> String {
        let m = Int(seconds / 60)
        return m < 60 ? "\(m)m" : m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
    }
    private static let arabic: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "ar@numbers=arab")
        return f
    }()
    static func arabicDigits(_ n: Int) -> String { arabic.string(from: n as NSNumber) ?? "\(n)" }
}
