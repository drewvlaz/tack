import SwiftUI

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

extension Optional {
    var isPresent: Bool {
        get { self != nil }
        set { if !newValue { self = nil } }
    }
}
