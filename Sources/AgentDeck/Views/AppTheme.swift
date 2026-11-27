import AgentDeckKit
import SwiftUI

// MARK: - Appearance settings (preset, scheme, density, transparency, motion)

enum ThemePreset: String, CaseIterable, Identifiable {
    case snowflake, aurora, sunset, graphite, midnight

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .snowflake: "Snowflake"
        case .aurora: "Aurora"
        case .sunset: "Sunset"
        case .graphite: "Graphite"
        case .midnight: "Midnight"
        }
    }

    /// Midnight is a dark-only theme.
    var forcesDark: Bool { self == .midnight }
}

enum AppearanceScheme: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: tr("System")
        case .light: tr("Light")
        case .dark: tr("Dark")
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum Density: String, CaseIterable, Identifiable {
    case compact, comfortable

    var id: String { rawValue }

    var displayName: String {
        self == .compact ? tr("Compact") : tr("Comfortable")
    }

    var rowPadding: CGFloat { self == .compact ? 7 : 11 }
    var sectionSpacing: CGFloat { self == .compact ? 14 : 20 }
}

/// A color blob of the gradient background.
struct Blob {
    var color: Color
    var center: UnitPoint
    /// Radius relative to the window's longer side.
    var radius: CGFloat
}

struct Palette {
    var base: Color
    var blobs: [Blob]
    var accent: Color
    /// Gradient of primary buttons (green → teal in the default theme).
    var primary: [Color]
    var isDark: Bool

    var cardFill: Color { isDark ? Color.white.opacity(0.07) : Color.white.opacity(0.66) }
    var cardSolid: Color { isDark ? Color(hex: 0x23272E) : Color(hex: 0xFBFCFD) }
    var cardStroke: Color { isDark ? Color.white.opacity(0.10) : Color.white.opacity(0.9) }
    var fieldFill: Color { isDark ? Color.white.opacity(0.08) : Color.white.opacity(0.75) }
    /// Sidebar panel: translucent veil over the same background as the content.
    var sidebarFill: Color { isDark ? Color.black.opacity(0.18) : Color.white.opacity(0.38) }
}

extension ThemePreset {
    func palette(dark: Bool) -> Palette {
        let isDark = dark || forcesDark
        switch (self, isDark) {
        case (.snowflake, false):
            // Grey-blue base, light blue on the right, mint at the bottom right.
            return Palette(
                base: Color(hex: 0xE4E9EF),
                blobs: [
                    Blob(color: Color(hex: 0xF7F9FB), center: UnitPoint(x: 0.05, y: 0.0), radius: 0.55),
                    Blob(color: Color(hex: 0xBFD7EF), center: UnitPoint(x: 0.95, y: 0.28), radius: 0.45),
                    Blob(color: Color(hex: 0x9FE0CC), center: UnitPoint(x: 0.45, y: 1.0), radius: 0.45),
                    Blob(color: Color(hex: 0x4CC495), center: UnitPoint(x: 0.82, y: 0.95), radius: 0.42),
                ],
                accent: Color(hex: 0x1F6FEB), primary: [Color(hex: 0x1DB57F), Color(hex: 0x1FA7BC)], isDark: false
            )
        case (.snowflake, true):
            return Palette(
                base: Color(hex: 0x14181D),
                blobs: [
                    Blob(color: Color(hex: 0x1E3A55), center: UnitPoint(x: 0.95, y: 0.25), radius: 0.5),
                    Blob(color: Color(hex: 0x0F5C47), center: UnitPoint(x: 0.82, y: 0.95), radius: 0.45),
                    Blob(color: Color(hex: 0x16443F), center: UnitPoint(x: 0.4, y: 1.0), radius: 0.4),
                ],
                accent: Color(hex: 0x3B8BFF), primary: [Color(hex: 0x1DB57F), Color(hex: 0x1FA7BC)], isDark: true
            )
        case (.aurora, false):
            return Palette(
                base: Color(hex: 0xE8EAF5),
                blobs: [
                    Blob(color: Color(hex: 0xC6B8F5), center: UnitPoint(x: 0.1, y: 0.95), radius: 0.5),
                    Blob(color: Color(hex: 0x8FE3C2), center: UnitPoint(x: 0.85, y: 0.85), radius: 0.45),
                    Blob(color: Color(hex: 0xA9DDF7), center: UnitPoint(x: 0.85, y: 0.05), radius: 0.45),
                ],
                accent: Color(hex: 0x6E56CF), primary: [Color(hex: 0x7C5CFF), Color(hex: 0x22B8CF)], isDark: false
            )
        case (.aurora, true):
            return Palette(
                base: Color(hex: 0x15141F),
                blobs: [
                    Blob(color: Color(hex: 0x3B2A78), center: UnitPoint(x: 0.1, y: 0.95), radius: 0.5),
                    Blob(color: Color(hex: 0x0E5A4A), center: UnitPoint(x: 0.85, y: 0.85), radius: 0.45),
                    Blob(color: Color(hex: 0x15456B), center: UnitPoint(x: 0.85, y: 0.05), radius: 0.4),
                ],
                accent: Color(hex: 0x9B87F5), primary: [Color(hex: 0x7C5CFF), Color(hex: 0x22B8CF)], isDark: true
            )
        case (.sunset, false):
            return Palette(
                base: Color(hex: 0xF3ECE9),
                blobs: [
                    Blob(color: Color(hex: 0xFFB896), center: UnitPoint(x: 0.88, y: 0.9), radius: 0.45),
                    Blob(color: Color(hex: 0xF7AECB), center: UnitPoint(x: 0.2, y: 1.0), radius: 0.45),
                    Blob(color: Color(hex: 0xFFE2A8), center: UnitPoint(x: 0.9, y: 0.08), radius: 0.4),
                ],
                accent: Color(hex: 0xE2541B), primary: [Color(hex: 0xFF7A45), Color(hex: 0xF0508C)], isDark: false
            )
        case (.sunset, true):
            return Palette(
                base: Color(hex: 0x1C1517),
                blobs: [
                    Blob(color: Color(hex: 0x6B2E1C), center: UnitPoint(x: 0.88, y: 0.9), radius: 0.45),
                    Blob(color: Color(hex: 0x5E1F3D), center: UnitPoint(x: 0.2, y: 1.0), radius: 0.45),
                ],
                accent: Color(hex: 0xFF8A4C), primary: [Color(hex: 0xFF7A45), Color(hex: 0xF0508C)], isDark: true
            )
        case (.graphite, false):
            return Palette(
                base: Color(hex: 0xE8E9EB),
                blobs: [
                    Blob(color: Color(hex: 0xF8F8F9), center: UnitPoint(x: 0.1, y: 0.05), radius: 0.5),
                    Blob(color: Color(hex: 0xCDD0D5), center: UnitPoint(x: 0.9, y: 0.9), radius: 0.5),
                ],
                accent: Color(hex: 0x4B5563), primary: [Color(hex: 0x4B5563), Color(hex: 0x1F2937)], isDark: false
            )
        case (.graphite, true):
            return Palette(
                base: Color(hex: 0x161718),
                blobs: [Blob(color: Color(hex: 0x2B2D31), center: UnitPoint(x: 0.9, y: 0.9), radius: 0.55)],
                accent: Color(hex: 0xA1A7B3), primary: [Color(hex: 0x6B7280), Color(hex: 0x374151)], isDark: true
            )
        case (.midnight, _):
            return Palette(
                base: Color(hex: 0x0C1222),
                blobs: [
                    Blob(color: Color(hex: 0x1D3A8A), center: UnitPoint(x: 0.85, y: 0.9), radius: 0.5),
                    Blob(color: Color(hex: 0x4A1D8F), center: UnitPoint(x: 0.1, y: 1.0), radius: 0.45),
                    Blob(color: Color(hex: 0x0B5E86), center: UnitPoint(x: 0.9, y: 0.08), radius: 0.35),
                ],
                accent: Color(hex: 0x5B8CFF), primary: [Color(hex: 0x4F7CFF), Color(hex: 0x8B5CF6)], isDark: true
            )
        }
    }
}

// MARK: - Theme access from views

extension AppModel {
    func palette(for scheme: ColorScheme) -> Palette {
        themePreset.palette(dark: scheme == .dark)
    }

    /// Effective scheme to force on the window (nil = follows the system).
    var preferredScheme: ColorScheme? {
        themePreset.forcesDark ? .dark : appearance.colorScheme
    }
}

/// Current palette, read from the model and the color scheme.
struct ThemeReader<Content: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: (Palette) -> Content

    var body: some View {
        content(model.palette(for: scheme))
    }
}

/// Gradient background made of color blobs.
struct AppBackground: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = model.palette(for: scheme)
        GeometryReader { geometry in
            let side = max(geometry.size.width, geometry.size.height)
            ZStack {
                palette.base
                if !model.reduceTransparency {
                    ForEach(Array(palette.blobs.enumerated()), id: \.offset) { _, blob in
                        RadialGradient(
                            colors: [blob.color.opacity(palette.isDark ? 0.75 : 0.9), blob.color.opacity(0)],
                            center: blob.center, startRadius: 0, endRadius: side * blob.radius
                        )
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Button styles

/// Primary capsule button with a gradient.
struct GradientButtonStyle: ButtonStyle {
    var colors: [Color]? = nil

    func makeBody(configuration: Configuration) -> some View {
        GradientButtonBody(configuration: configuration, override: colors)
    }

    private struct GradientButtonBody: View {
        @Environment(AppModel.self) private var model
        @Environment(\.colorScheme) private var scheme
        @Environment(\.isEnabled) private var isEnabled
        let configuration: Configuration
        let override: [Color]?

        var body: some View {
            let colors = override ?? model.palette(for: scheme).primary
            configuration.label
                .font(.callout.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)))
                .shadow(color: colors[0].opacity(isEnabled ? 0.35 : 0), radius: 8, y: 3)
                .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .contentShape(Capsule())
        }
    }
}

/// Soft tinted secondary button.
struct SoftButtonStyle: ButtonStyle {
    var tint: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        SoftButtonBody(configuration: configuration, tint: tint)
    }

    private struct SoftButtonBody: View {
        @Environment(AppModel.self) private var model
        @Environment(\.colorScheme) private var scheme
        @Environment(\.isEnabled) private var isEnabled
        let configuration: Configuration
        let tint: Color?

        var body: some View {
            let color = tint ?? model.palette(for: scheme).accent
            configuration.label
                .font(.callout.weight(.medium))
                .foregroundStyle(color)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(color.opacity(configuration.isPressed ? 0.2 : 0.1))
                )
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: 7))
        }
    }
}

extension ButtonStyle where Self == GradientButtonStyle {
    static var gradient: GradientButtonStyle { GradientButtonStyle() }
    static func gradient(_ colors: [Color]) -> GradientButtonStyle { GradientButtonStyle(colors: colors) }
}

extension ButtonStyle where Self == SoftButtonStyle {
    static var soft: SoftButtonStyle { SoftButtonStyle() }
    static func soft(_ tint: Color) -> SoftButtonStyle { SoftButtonStyle(tint: tint) }
}

/// Semantic colors (success, warning, danger).
enum Semantic {
    static let success = Color(hex: 0x2FBF71)
    static let warning = Color(hex: 0xF5A524)
    static let danger = Color(hex: 0xEF4F5A)
    static let dangerGradient = [Color(hex: 0xF4747A), Color(hex: 0xE5484F)]
}
