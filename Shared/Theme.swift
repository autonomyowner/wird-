import SwiftUI

extension Color {
    init(hex: UInt32, _ a: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255, opacity: a)
    }
}

extension Color {
    /// Picks a colour from the window's own light or dark appearance.
    init(light: Color, dark: Color) {
        let l = NSColor(light), d = NSColor(dark)
        self.init(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? d : l })
    }
}

enum Look: String, CaseIterable {
    case light, dark, auto
    var name: String { switch self { case .light: "Light"; case .dark: "Dark"; case .auto: "Match this Mac" } }
    /// Nil lets the window follow the system.
    var appearance: NSAppearance? {
        switch self {
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        case .auto: nil
        }
    }
}

/// Tokens copied from dibaw.com's light and dark themes.
enum Theme {
    static let background = Color(light: Color(hex: 0xF5F8F5), dark: Color(hex: 0x060807))
    static let card = Color(light: .white, dark: Color(hex: 0x0D0F10))
    static let ink = Color(light: Color(hex: 0x0B1F16), dark: Color(hex: 0xF2F4F2))
    static let muted = Color(light: Color(hex: 0x51635A), dark: Color(hex: 0x9AA39C))
    static let secondary = Color(light: Color(hex: 0xE9EFEA), dark: Color(hex: 0x17191A))
    static let hairline = Color(light: Color(hex: 0x0B1F16, 0.10), dark: Color(hex: 0xFFFFFF, 0.09))
    static let lime = Color(hex: 0xC6F24E)
    static let onLime = Color(hex: 0x0B2010)
    static let green = Color(hex: 0x5FB87A)
    /// Accent text and icons: the site uses deep green on light and lime itself on dark.
    static let leaf = Color(light: Color(hex: 0x3A7411), dark: Color(hex: 0xC6F24E))
    static let red = Color(light: Color(hex: 0xC62A2F), dark: Color(hex: 0xE5484D))

    /// The history squares, from no dhikr to the most. They get stronger against the background in both themes.
    static let heat = [Color(light: Color(hex: 0xE6ECE7), dark: Color(hex: 0x1C1F20)),
                       Color(light: Color(hex: 0xD3F285), dark: Color(hex: 0x17452C)),
                       Color(light: Color(hex: 0x97D65C), dark: Color(hex: 0x2B7D4C)),
                       Color(light: Color(hex: 0x4BA567), dark: Color(hex: 0x6CC265)),
                       Color(light: Color(hex: 0x1F6B3F), dark: Color(hex: 0xC6F24E))]

    // Surfaces that sit on the gradient.
    static let glass = Color(light: Color(hex: 0xFFFFFF, 0.70), dark: Color(hex: 0xFFFFFF, 0.14))
    static let track = Color(light: Color(hex: 0xFFFFFF, 0.45), dark: Color(hex: 0xFFFFFF, 0.08))
    static let thumb = Color(light: .white, dark: Color(hex: 0xFFFFFF, 0.20))
    static let emptyTile = Color(light: Color(hex: 0xFFFFFF, 0.62), dark: Color(hex: 0xFFFFFF, 0.12))
    /// Muted text loses contrast over the bright part of the dark gradient, so it is lighter there.
    static let mutedOnMesh = Color(light: Color(hex: 0x51635A), dark: Color(hex: 0xFFFFFF, 0.74))
    /// Drawn on top of lime, so it stays dark in both themes.
    static let ringOnLime = Color(light: Color(hex: 0x3A7411), dark: Color(hex: 0x0F7A45))
    static let toast = Color(light: Color(hex: 0x0B1F16), dark: Color(hex: 0x1A1D1E))
    static let shadow = Color(light: Color(hex: 0x0B1F16), dark: .black)

    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.78)
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.86)
}

/// The site's hero gradient, in both themes.
struct MeshBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { g in
            ZStack {
                if scheme == .dark { dark(g.size) } else { light(g.size) }
            }
        }
        // The glows reach far past the card. Clipping hides that but would still let them swallow clicks.
        .allowsHitTesting(false)
    }

    @ViewBuilder private func light(_ s: CGSize) -> some View {
        LinearGradient(colors: [Color(hex: 0xF3FAF4), Color(hex: 0xE1F3E6)], startPoint: .top, endPoint: .bottom)
        glow(s, 1, 0.9, 0.85, 0.9, [(0x2EBE7A, 0.50, 0), (0x60D096, 0.26, 0.5), (0x60D096, 0, 1)])
        glow(s, 0.02, 0.6, 0.5, 0.6, [(0xC6F24E, 0.42, 0), (0xC6F24E, 0, 1)])
    }

    @ViewBuilder private func dark(_ s: CGSize) -> some View {
        LinearGradient(colors: [Color(hex: 0x001620), Color(hex: 0x011313)], startPoint: .top, endPoint: .bottom)
        glow(s, 0.86, 0.55, 1.28, 2.18, [(0x047549, 0.87, 0), (0x03603C, 0.68, 0.14), (0x02482D, 0.48, 0.28), (0x01311E, 0.29, 0.44),
                                         (0x011C11, 0.14, 0.60), (0x000E08, 0.04, 0.76), (0x000000, 0, 0.90)])
        glow(s, 1, 0.88, 1.11, 1.09, [(0x07B773, 0.98, 0), (0x05965E, 0.76, 0.14), (0x047247, 0.54, 0.28), (0x024D30, 0.33, 0.44),
                                      (0x012C1B, 0.16, 0.60), (0x00160D, 0.05, 0.76), (0x000000, 0, 0.90)])
        glow(s, 0.02, 0.68, 0.26, 0.32, [(0x034D30, 0.97, 0), (0x023F27, 0.76, 0.14), (0x01301E, 0.53, 0.28), (0x012014, 0.33, 0.44),
                                         (0x00120B, 0.16, 0.60), (0x000905, 0.05, 0.76), (0x000000, 0, 0.90)])
    }

    /// One CSS-style radial gradient: centre and radii as fractions, then (colour, opacity, stop).
    private func glow(_ s: CGSize, _ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ stops: [(UInt32, Double, CGFloat)]) -> some View {
        Ellipse()
            .fill(EllipticalGradient(stops: stops.map { .init(color: Color(hex: $0.0, $0.1), location: $0.2) }))
            .frame(width: s.width * rx * 2, height: s.height * ry * 2)
            .position(x: s.width * cx, y: s.height * cy)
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
    private static func grouped(_ locale: String) -> NumberFormatter {
        let f = NumberFormatter()
        f.locale = Locale(identifier: locale)
        f.numberStyle = .decimal
        return f
    }
    private static let arabic = grouped("ar@numbers=arab"), plain = grouped("en_US")
    /// 25,000 or ٢٥٬٠٠٠.
    static func number(_ n: Int, arabic useArabic: Bool) -> String { (useArabic ? arabic : plain).string(from: n as NSNumber) ?? "\(n)" }
}

private struct Clickable: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { content.allowsHitTesting(on) }
}

extension AnyTransition {
    /// A view on its way out stops catching clicks at once, so whatever is under it works straight away.
    static var clickThrough: AnyTransition { .modifier(active: Clickable(on: false), identity: Clickable(on: true)) }
}
