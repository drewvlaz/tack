import SwiftUI

struct ItemCard: View {
    let item: BoardItem
    let size: CGSize
    let transition: Namespace.ID

    var body: some View {
        switch item.content {
        case .product(let product):
            RemoteImage(image: product.images.first)
                .frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: Theme.Radius.card))
                .matchedTransitionSource(id: item.id, in: transition) {
                    $0.clipShape(.rect(cornerRadius: Theme.Radius.card))
                }
                .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
        case .text(let text):
            Text(text.textContent)
                .font(Font(text.font(size: text.fontSize(resizing: item.frame.size, to: size))))
                .foregroundStyle(text.color)
                .multilineTextAlignment(text.alignment)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: size.width, alignment: text.frameAlignment)
                .frame(height: size.height, alignment: .top)
                .matchedTransitionSource(id: item.id, in: transition)
        case .unsupported:
            EmptyView()
        }
    }
}

extension BoardItem {
    var hitFrame: CGRect {
        guard let text else { return frame }
        let textHeight = (text.textContent as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: text.font(size: text.fontSize)],
            context: nil
        ).height
        return CGRect(x: x, y: y, width: width, height: max(height, textHeight))
    }
}

extension TextNote {
    var fontSize: Double { textFontSize ?? 16 }

    func fontSize(resizing old: CGSize, to new: CGSize) -> Double {
        fontSize * sqrt((new.width * new.height) / max(old.width * old.height, 1))
    }

    func font(size: Double) -> UIFont {
        let weight: UIFont.Weight = switch textWeight ?? 400 {
        case ..<450: .regular
        case ..<550: .medium
        case ..<650: .semibold
        default: .bold
        }
        return .systemFont(ofSize: size, weight: weight)
    }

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
