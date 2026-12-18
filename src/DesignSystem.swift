import SwiftUI
import AppKit

// MARK: - Sistema de diseño de Enki
//
// Tokens y piezas visuales compartidas por la superficie, los ajustes y el
// asistente de primer arranque. La intención es un lenguaje oscuro, de cristal,
// con un halo rojo (usuario) o verde (agente) y tipografía limpia.

enum EnkiTheme {
    enum Palette {
        static let base = Color(red: 0.031, green: 0.031, blue: 0.039)       // #08080A
        static let panelTop = Color(red: 0.105, green: 0.043, blue: 0.051)   // #1B0B0D
        static let panelMid = Color(red: 0.063, green: 0.031, blue: 0.035)
        static let panelBottom = Color(red: 0.090, green: 0.039, blue: 0.047)

        static let brand = Color(red: 1.0, green: 0.176, blue: 0.176)        // #FF2D2D
        static let agent = Color(red: 0.208, green: 0.878, blue: 0.478)      // #35E07A

        static let card = Color.white.opacity(0.045)
        static let cardStrong = Color.white.opacity(0.07)
        static let stroke = Color.white.opacity(0.09)
        static let strokeStrong = Color.white.opacity(0.16)

        static let textPrimary = Color.white.opacity(0.92)
        static let textSecondary = Color.white.opacity(0.64)
        static let textTertiary = Color.white.opacity(0.40)
        static let textFaint = Color.white.opacity(0.28)

        static let danger = Color(red: 1.0, green: 0.36, blue: 0.36)
        static let success = Color(red: 0.36, green: 0.90, blue: 0.52)
        static let warning = Color(red: 1.0, green: 0.78, blue: 0.32)
    }

    enum Radius {
        static let panel: CGFloat = 30
        static let card: CGFloat = 14
        static let control: CGFloat = 9
        static let field: CGFloat = 11
        static let avatar: CGFloat = 16
    }

    enum Space {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 18
        static let xl: CGFloat = 24
    }

    /// Grosores de trazo compartidos.
    enum Stroke {
        static let panel: CGFloat = 1.3
        static let panelInner: CGFloat = 0.8
        static let hairline: CGFloat = 1
    }

    /// Halo exterior rojo/verde del panel: radio e intensidad reutilizables.
    enum Glow {
        static let nearRadius: CGFloat = 18
        static let farRadius: CGFloat = 40
        static let nearStrength: Double = 0.50
        static let farStrength: Double = 0.24
        static let liftRadius: CGFloat = 22
        static let liftStrength: Double = 0.55
    }

    enum Typo {
        static func title(_ size: CGFloat = 20) -> SwiftUI.Font {
            .system(size: size, weight: .semibold)
        }
        static func body(_ size: CGFloat = 13) -> SwiftUI.Font {
            .system(size: size, weight: .regular)
        }
        static func label(_ size: CGFloat = 12.5) -> SwiftUI.Font {
            .system(size: size, weight: .medium)
        }
        static func caption(_ size: CGFloat = 11) -> SwiftUI.Font {
            .system(size: size, weight: .regular)
        }
        static func mono(_ size: CGFloat = 11) -> SwiftUI.Font {
            .system(size: size, weight: .regular, design: .monospaced)
        }
    }
}

// MARK: - Fondo de cristal

/// Capas de fondo del panel: base oscura, gradiente cálido, halos del color de
/// estado y vetas suaves que recuerdan al mármol del mockup sin usar imágenes.
struct EnkiGlassBackdrop: View {
    var accent: Color
    var dim: Double

    var body: some View {
        ZStack {
            EnkiTheme.Palette.base.opacity(dim)
            LinearGradient(
                colors: [
                    EnkiTheme.Palette.panelTop.opacity(0.94 * dim),
                    EnkiTheme.Palette.panelMid.opacity(0.90 * dim),
                    EnkiTheme.Palette.panelBottom.opacity(0.94 * dim),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [accent.opacity(0.22 * dim), .clear],
                center: .topLeading, startRadius: 6, endRadius: 560
            )
            RadialGradient(
                colors: [accent.opacity(0.13 * dim), .clear],
                center: .bottomTrailing, startRadius: 6, endRadius: 480
            )
            LinearGradient(
                colors: [.clear, Color.white.opacity(0.035 * dim), .clear],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            LinearGradient(
                colors: [.clear, Color.white.opacity(0.022 * dim), .clear],
                startPoint: .bottomLeading, endPoint: .topTrailing
            )
        }
    }
}

// MARK: - Panel y tarjetas

struct EnkiPanelStyle: ViewModifier {
    var accent: Color
    var border: Color
    var glow: Double
    var borderOpacity: Double
    var radius: CGFloat = EnkiTheme.Radius.panel

    func body(content: Content) -> some View {
        content
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                border.opacity(0.85 * borderOpacity),
                                border.opacity(0.42 * borderOpacity),
                                border.opacity(0.70 * borderOpacity),
                            ],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        lineWidth: EnkiTheme.Stroke.panel
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius - 1, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.07 * min(1, borderOpacity + 0.25)),
                                  lineWidth: EnkiTheme.Stroke.panelInner)
                    .padding(1)
            )
            .shadow(color: accent.opacity(EnkiTheme.Glow.nearStrength * glow),
                    radius: EnkiTheme.Glow.nearRadius)
            .shadow(color: accent.opacity(EnkiTheme.Glow.farStrength * glow),
                    radius: EnkiTheme.Glow.farRadius)
            .shadow(color: Color.black.opacity(EnkiTheme.Glow.liftStrength),
                    radius: EnkiTheme.Glow.liftRadius, y: 10)
    }
}

struct EnkiCard<Content: View>: View {
    var padding: CGFloat
    var content: Content

    init(padding: CGFloat = 14, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EnkiTheme.Radius.card, style: .continuous)
                    .fill(EnkiTheme.Palette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: EnkiTheme.Radius.card, style: .continuous)
                    .strokeBorder(EnkiTheme.Palette.stroke, lineWidth: 1)
            )
    }
}

struct EnkiSectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(1.2)
            .foregroundStyle(EnkiTheme.Palette.textFaint)
    }
}

// MARK: - Controles

struct EnkiIconButton: View {
    let systemName: String
    let tip: String
    var active: Bool = false
    var tint: Color = EnkiTheme.Palette.textPrimary
    var size: CGFloat = 32
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.40, weight: .semibold))
                .foregroundStyle(active ? Color.white : EnkiTheme.Palette.textSecondary)
                .frame(width: size, height: size)
                .background(
                    Circle().fill(active
                                  ? tint.opacity(0.30)
                                  : Color.white.opacity(0.08))
                )
                .overlay(
                    Circle().strokeBorder(active
                                          ? tint.opacity(0.70)
                                          : Color.white.opacity(0.12),
                                          lineWidth: 1)
                )
                .shadow(color: active ? tint.opacity(0.45) : .clear, radius: 9)
                .contentShape(Circle())
        }
        .buttonStyle(EnkiPressButtonStyle())
        .help(tip)
    }
}

/// Botón de icono con feedback de pulsación ligero (sin @State: el compilador
/// de línea de órdenes de este Mac no resuelve las macros de SwiftUI).
struct EnkiPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .brightness(configuration.isPressed ? 0.10 : 0)
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

struct EnkiPrimaryButtonStyle: ButtonStyle {
    var tint: Color = EnkiTheme.Palette.brand

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 15)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: EnkiTheme.Radius.control, style: .continuous)
                    .fill(LinearGradient(colors: [tint.opacity(0.96), tint.opacity(0.68)],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: EnkiTheme.Radius.control, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
            )
            .shadow(color: tint.opacity(configuration.isPressed ? 0.15 : 0.40), radius: 10)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .contentShape(Rectangle())
    }
}

struct EnkiSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(EnkiTheme.Palette.textSecondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: EnkiTheme.Radius.control, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.10 : 0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: EnkiTheme.Radius.control, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
            )
            .contentShape(Rectangle())
    }
}

// MARK: - Campos

struct EnkiFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(EnkiTheme.Typo.body(13))
            .foregroundStyle(EnkiTheme.Palette.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: EnkiTheme.Radius.field, style: .continuous)
                    .fill(Color.white.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: EnkiTheme.Radius.field, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            )
    }
}

// MARK: - Varios

extension View {
    func enkiPanel(accent: Color, border: Color? = nil, glow: Double, borderOpacity: Double = 1) -> some View {
        modifier(EnkiPanelStyle(accent: accent,
                                border: border ?? accent,
                                glow: glow,
                                borderOpacity: borderOpacity))
    }

    func enkiField() -> some View {
        modifier(EnkiFieldStyle())
    }
}
