//
//  JARVISTheme.swift
//  JARVISApp
//
//  JARVIS Design System — Premium autonomous AI command center.
//  Cinematic dark interface, glass surfaces, cyan/teal energy accents.
//

import SwiftUI

// MARK: - Color Palette

extension Color {
    // MARK: - Brand
    static let jarvisCyan = Color(red: 0.0, green: 0.78, blue: 0.92)      // Primary energy accent
    static let jarvisTeal = Color(red: 0.2, green: 0.85, blue: 0.75)      // Secondary accent
    static let jarvisAmber = Color(red: 0.98, green: 0.65, blue: 0.25)    // Warning / attention

    // MARK: - Surface (dark cinematic)
    static let jarvisBackground = Color(red: 0.06, green: 0.07, blue: 0.09)
    static let jarvisSurface = Color(red: 0.09, green: 0.10, blue: 0.13)
    static let jarvisSurfaceElevated = Color(red: 0.11, green: 0.12, blue: 0.16)
    static let jarvisCard = Color(red: 0.10, green: 0.11, blue: 0.15)

    // MARK: - Glass
    static let jarvisGlass = Color.white.opacity(0.06)
    static let jarvisGlassBorder = Color.white.opacity(0.10)

    // MARK: - Text
    static let jarvisTextPrimary = Color.white
    static let jarvisTextSecondary = Color.white.opacity(0.65)
    static let jarvisTextTertiary = Color.white.opacity(0.35)

    // MARK: - Status
    static let jarvisOnline = Color.green
    static let jarvisOffline = Color.red
    static let jarvisPending = Color.orange
}

// MARK: - Typography

enum JARVISFont {
    static let display = Font.system(size: 34, weight: .bold, design: .rounded)
    static let title = Font.system(size: 24, weight: .semibold, design: .rounded)
    static let headline = Font.system(size: 17, weight: .semibold)
    static let body = Font.system(size: 16, weight: .regular)
    static let caption = Font.system(size: 13, weight: .medium)
    static let caption2 = Font.system(size: 11, weight: .regular)
    static let monospace = Font.system(size: 13, weight: .medium, design: .monospaced)
}

// MARK: - Glass Effect

struct GlassPanel: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.jarvisSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.4), radius: 20, x: 0, y: 10)
            )
    }
}

extension View {
    func glassPanel(cornerRadius: CGFloat = 16) -> some View {
        modifier(GlassPanel(cornerRadius: cornerRadius))
    }
}

// MARK: - Animated JARVIS Orb

struct JARVISOrb: View {
    @State private var pulse = false
    @State private var rotate = false
    @State private var breathe = false

    let size: CGFloat
    let isActive: Bool

    var body: some View {
        ZStack {
            // Outer glow ring
            Circle()
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.jarvisCyan.opacity(isActive ? 0.6 : 0.15),
                            Color.jarvisTeal.opacity(isActive ? 0.4 : 0.1),
                            Color.clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2
                )
                .frame(width: size + 24, height: size + 24)
                .scaleEffect(pulse ? 1.15 : 1.0)
                .animation(
                    .easeInOut(duration: 2.0).repeatForever(autoreverses: true),
                    value: pulse
                )

            // Inner energy swirl
            ForEach(0..<6, id: \.self) { i in
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.jarvisCyan.opacity(0.8),
                                Color.jarvisTeal.opacity(0.6)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 4, height: 4)
                    .offset(x: cos(Double(i) * .pi / 3) * (size / 2.6),
                            y: sin(Double(i) * .pi / 3) * (size / 2.6))
                    .rotationEffect(.degrees(rotate ? 360 : 0))
                    .animation(
                        .linear(duration: 4.0).repeatForever(autoreverses: false),
                        value: rotate
                    )
            }

            // Core orb
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.jarvisCyan.opacity(isActive ? 0.9 : 0.4),
                            Color.jarvisTeal.opacity(isActive ? 0.6 : 0.2),
                            Color.jarvisSurface.opacity(0.8)
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: size / 2
                    )
                )
                .frame(width: size, height: size)
                .scaleEffect(breathe ? 1.02 : 0.98)
                .animation(
                    .easeInOut(duration: 3.0).repeatForever(autoreverses: true),
                    value: breathe
                )
                .overlay(
                    Circle()
                        .stroke(Color.jarvisCyan.opacity(isActive ? 0.5 : 0.2), lineWidth: 1.5)
                )
        }
        .onAppear {
            pulse = true
            rotate = true
            breathe = true
        }
    }
}

// MARK: - Status Pill

struct StatusPill: View {
    let label: String
    let status: Bool
    let detail: String?

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(status ? Color.jarvisOnline : Color.jarvisOffline)
                .frame(width: 7, height: 7)
                .scaleEffect(status ? 1.0 : 0.8)
                .animation(status ? .easeInOut(duration: 1.5).repeatForever(autoreverses: true) : .default, value: status)

            Text(label)
                .font(JARVISFont.caption)
                .foregroundColor(Color.jarvisTextSecondary)

            if let detail = detail {
                Text(detail)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.jarvisGlass)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(Color.jarvisGlassBorder, lineWidth: 0.5)
        )
    }
}

// MARK: - Section Header

struct SectionHeader: View {
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Empty State

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 50, weight: .light))
                .foregroundColor(Color.jarvisTextTertiary)
            Text(title)
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)
            Text(subtitle)
                .font(JARVISFont.body)
                .foregroundColor(Color.jarvisTextSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
