import SwiftUI

enum Theme {
    static let surface = color(light: 0xF7F7F5, dark: 0x131417)
    static let surfaceRaised = color(light: 0xFFFFFF, dark: 0x1E2026)
    static let surfaceMuted = color(light: 0xF0F0EE, dark: 0x272A32)
    static let border = color(light: 0xE5E5E3, dark: 0x32353F)
    static let fg = color(light: 0x171717, dark: 0xEDEEF2)
    static let fgMuted = color(light: 0x737373, dark: 0x9397A8)
    static let fgSubtle = color(light: 0xA3A3A3, dark: 0x606270)
    static let canvasDot = color(light: 0xC9C9C4, dark: 0x2A2D35)
    // iOS always draws white text on the system paste button.
    static let pasteButton = color(light: 0x171717, dark: 0x4A4E5C)
    static let danger = color(light: 0xDC2626, dark: 0xF87171)

    enum Radius {
        static let md: CGFloat = 6
        static let lg: CGFloat = 12
        static let card: CGFloat = 16
    }

    static let cardSpring = Animation.interpolatingSpring(stiffness: 300, damping: 30)
    static let panelSpring = Animation.interpolatingSpring(stiffness: 350, damping: 35)
    static let dotSpacing: CGFloat = 24

    private nonisolated static func color(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { @Sendable traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat(hex >> 16 & 0xFF) / 255,
                green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

struct Eyebrow: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.medium))
            .tracking(1.6)
            .foregroundStyle(Theme.fgMuted)
            .accessibilityLabel(text)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Theme.surface)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Theme.fg, in: .rect(cornerRadius: Theme.Radius.md))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
    }
}

struct PressableCardStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(Theme.cardSpring, value: configuration.isPressed)
    }
}

struct LabeledField<Field: View, Accessory: View>: View {
    let label: String
    var error: String?
    @ViewBuilder var field: Field
    @ViewBuilder var accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(Theme.fgMuted)
                    .accessibilityHidden(true)
                Spacer()
                accessory
            }
            field
                .accessibilityLabel(label)
                .font(.body)
                .foregroundStyle(Theme.fg)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(minHeight: 44)
                .background(Theme.surfaceRaised, in: .rect(cornerRadius: Theme.Radius.md))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.Radius.md)
                        .strokeBorder(error == nil ? Theme.border : Theme.danger, lineWidth: error == nil ? 1 : 2)
                }
            if let error {
                ErrorText(message: error)
            }
        }
    }
}

extension LabeledField where Accessory == EmptyView {
    init(label: String, error: String? = nil, @ViewBuilder field: () -> Field) {
        self.init(label: label, error: error, field: field, accessory: { EmptyView() })
    }
}

struct ErrorText: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle")
            .font(.caption)
            .foregroundStyle(Theme.danger)
    }
}

struct Pulse: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            Theme.surfaceMuted
        } else {
            Theme.surfaceMuted.phaseAnimator([0.5, 1]) { content, opacity in
                content.opacity(opacity)
            } animation: { _ in .easeInOut(duration: 0.7) }
        }
    }
}

struct DotGrid: View {
    private static let tile: UIImage = {
        let size = CGSize(width: Theme.dotSpacing, height: Theme.dotSpacing)
        return UIGraphicsImageRenderer(size: size).image { context in
            context.cgContext.fillEllipse(in: CGRect(x: 11, y: 11, width: 2, height: 2))
        }.withRenderingMode(.alwaysTemplate)
    }()

    var body: some View {
        Image(uiImage: Self.tile)
            .resizable(resizingMode: .tile)
            .foregroundStyle(Theme.canvasDot)
            .accessibilityHidden(true)
    }
}
