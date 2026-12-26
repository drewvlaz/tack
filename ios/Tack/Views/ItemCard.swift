import SwiftUI

struct ItemCard: View {
    let item: BoardItem
    let zoom: Namespace.ID

    var body: some View {
        switch item.content {
        case .product(let product): productCard(product)
        case .text(let text): textCard(text)
        case .unsupported: EmptyView()
        }
    }

    private func productCard(_ product: Product) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            RemoteImage(image: product.images.first)
                .aspectRatio(cardAspect(item), contentMode: .fit)
                .clipShape(.rect(cornerRadius: Theme.Radius.card))
                .matchedTransitionSource(id: item.id, in: zoom) {
                    $0.clipShape(.rect(cornerRadius: Theme.Radius.card))
                }
                .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayTitle)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.fg)
                    .lineLimit(1)
                if let price = product.formattedPrice {
                    Text(price)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(Theme.fgMuted)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(Theme.surface.opacity(0.9), in: .rect(cornerRadius: Theme.Radius.md))
        }
        .accessibilityElement(children: .combine)
    }

    private func textCard(_ text: TextNote) -> some View {
        Text(text.textContent)
            .font(.system(textStyle(text)).weight(weight(text)))
            .foregroundStyle(text.color)
            .multilineTextAlignment(text.alignment)
            .lineLimit(10)
            .frame(maxWidth: .infinity, alignment: text.frameAlignment)
            .padding(12)
            .background(Theme.surface, in: .rect(cornerRadius: Theme.Radius.card))
            .contentShape(.rect)
            .matchedTransitionSource(id: item.id, in: zoom) {
                $0.clipShape(.rect(cornerRadius: Theme.Radius.card))
            }
    }

    private func textStyle(_ text: TextNote) -> Font.TextStyle {
        switch text.textFontSize ?? 16 {
        case ..<14: .footnote
        case ..<20: .callout
        case ..<26: .title3
        default: .title2
        }
    }

    private func weight(_ text: TextNote) -> Font.Weight {
        switch text.textWeight ?? 400 {
        case ..<450: .regular
        case ..<550: .medium
        case ..<650: .semibold
        default: .bold
        }
    }
}

extension TextNote {
    var color: Color {
        switch textColorToken {
        case "fg-muted": Theme.fgMuted
        case "fg-subtle": Theme.fgSubtle
        default: Theme.fg
        }
    }

    var alignment: TextAlignment {
        switch textAlign {
        case .center: .center
        case .right: .trailing
        case .left, nil: .leading
        }
    }

    var frameAlignment: SwiftUI.Alignment {
        switch textAlign {
        case .center: .center
        case .right: .trailing
        case .left, nil: .leading
        }
    }
}

extension Product {
    var formattedPrice: String? {
        price?.formatted(.currency(code: currency))
    }

    var sourceHost: String? {
        URL(string: sourceUrl)?.host()?.replacing(/^www\./, with: "")
    }
}
