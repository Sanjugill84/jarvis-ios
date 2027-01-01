import SwiftUI

// MARK: - JARVIS Color Palette

extension Color {
    // Primary Brand
    static let jarvisCyan = Color(hex: "00D4FF")
    static let jarvisTeal = Color(hex: "00BFA6")
    static let jarvisAmber = Color(hex: "FFB800")
    static let jarvisOrange = Color(hex: "FF6B00")

    // Semantic
    static let jarvisOnline = Color(hex: "00E676")
    static let jarvisOffline = Color(hex: "FF3D00")
    static let jarvisWarning = Color(hex: "FFAB00")

    // Surfaces
    static let jarvisBackground = Color(hex: "0A0F1A")
    static let jarvisSurface = Color(hex: "111827")
    static let jarvisSurfaceElevated = Color(hex: "1E293B")
    static let jarvisSurfaceHover = Color(hex: "2D3A4F")

    // Text
    static let jarvisTextPrimary = Color(hex: "F8FAFC")
    static let jarvisTextSecondary = Color(hex: "94A3B8")
    static let jarvisTextTertiary = Color(hex: "64748B")
    static let jarvisTextInverse = Color(hex: "0A0F1A")

    // Borders
    static let jarvisGlassBorder = Color(hex: "1E293B")
    static let jarvisBorder = Color(hex: "334155")

    // Accents
    static let jarvisPurple = Color(hex: "A855F7")
    static let jarvisPink = Color(hex: "EC4899")
    static let jarvisEmerald = Color(hex: "10B981")
    static let jarvisRose = Color(hex: "F43F5E")

    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - JARVIS Typography

struct JARVISFont {
    static let display = Font.system(.largeTitle, design: .rounded).weight(.bold)
    static let title = Font.system(.title, design: .rounded).weight(.semibold)
    static let title2 = Font.system(.title2, design: .rounded).weight(.semibold)
    static let title3 = Font.system(.title3, design: .rounded).weight(.medium)
    static let headline = Font.system(.headline, design: .rounded).weight(.semibold)
    static let body = Font.system(.body, design: .rounded)
    static let callout = Font.system(.callout, design: .rounded)
    static let subheadline = Font.system(.subheadline, design: .rounded)
    static let footnote = Font.system(.footnote, design: .rounded)
    static let caption = Font.system(.caption, design: .rounded)
    static let caption2 = Font.system(.caption2, design: .rounded)

    // Monospaced variants
    static let monoBody = Font.system(.body, design: .monospaced)
    static let monoCaption = Font.system(.caption, design: .monospaced)
    static let monoCaption2 = Font.system(.caption2, design: .monospaced)
    static let mono = Font.system(.body, design: .monospaced)
    static let monospace = Font.system(.body, design: .monospaced)
}

// MARK: - Glass Panel Modifier

struct GlassPanelModifier: ViewModifier {
    let cornerRadius: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color.jarvisSurfaceElevated.opacity(opacity))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.3), radius: 8, x: 0, y: 4)
            )
    }
}

extension View {
    func glassPanel(cornerRadius: CGFloat = 16, opacity: Double = 0.9) -> some View {
        modifier(GlassPanelModifier(cornerRadius: cornerRadius, opacity: opacity))
    }
}

// MARK: - Glass Card

struct GlassCard<Content: View>: View {
    let cornerRadius: CGFloat
    let content: Content

    init(cornerRadius: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    var body: some View {
        content
            .padding(16)
            .glassPanel(cornerRadius: cornerRadius)
    }
}

// MARK: - Gradient Backgrounds

struct JARVISGradients {
    static let primary = LinearGradient(
        colors: [Color.jarvisCyan, Color.jarvisTeal],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let surface = LinearGradient(
        colors: [Color.jarvisSurface, Color.jarvisSurfaceElevated],
        startPoint: .top,
        endPoint: .bottom
    )

    static let glow = RadialGradient(
        colors: [Color.jarvisCyan.opacity(0.3), Color.clear],
        center: .center,
        startRadius: 0,
        endRadius: 200
    )

    static let card = LinearGradient(
        colors: [Color.jarvisSurfaceElevated.opacity(0.9), Color.jarvisSurface.opacity(0.7)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - Animation Presets

struct JARVISAnimations {
    static let springDefault = Animation.spring(response: 0.4, dampingFraction: 0.8)
    static let springQuick = Animation.spring(response: 0.25, dampingFraction: 0.7)
    static let springBouncy = Animation.spring(response: 0.5, dampingFraction: 0.5)
    static let easeInOut = Animation.easeInOut(duration: 0.3)
    static let easeOut = Animation.easeOut(duration: 0.25)
}

// MARK: - Haptic Feedback

enum JARVIHaptic {
    case light
    case medium
    case heavy
    case success
    case warning
    case error
    case selection

    func trigger() {
        switch self {
        case .light: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .medium: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .heavy: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .selection: UISelectionFeedbackGenerator().selectionChanged()
        }
    }
}

// MARK: - Preview

#Preview {
    VStack(spacing: 20) {
        Text("JARVIS Theme")
            .font(JARVISFont.display)
            .foregroundColor(Color.jarvisTextPrimary)

        HStack(spacing: 16) {
            ColorSwatch(name: "Cyan", color: .jarvisCyan)
            ColorSwatch(name: "Teal", color: .jarvisTeal)
            ColorSwatch(name: "Amber", color: .jarvisAmber)
        }

        HStack(spacing: 16) {
            ColorSwatch(name: "Background", color: .jarvisBackground)
            ColorSwatch(name: "Surface", color: .jarvisSurface)
            ColorSwatch(name: "Elevated", color: .jarvisSurfaceElevated)
        }

        VStack(spacing: 8) {
            Text("Primary Gradient")
                .font(JARVISFont.caption)
            RoundedRectangle(cornerRadius: 12)
                .fill(JARVISGradients.primary)
                .frame(height: 60)
        }
    }
    .padding()
    .background(Color.jarvisBackground)
}

struct ColorSwatch: View {
    let name: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 8)
                .fill(color)
                .frame(width: 60, height: 60)
            Text(name)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
    }
}