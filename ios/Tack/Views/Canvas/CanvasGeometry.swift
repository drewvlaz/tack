import CoreGraphics

struct Viewport: Codable, Equatable {
    static let zoomRange: ClosedRange<CGFloat> = 0.05...3

    var offset = CGPoint.zero
    var zoom: CGFloat = 1

    func canvasPoint(_ screen: CGPoint) -> CGPoint {
        CGPoint(x: (screen.x + offset.x) / zoom, y: (screen.y + offset.y) / zoom)
    }

    func screenRect(_ canvas: CGRect) -> CGRect {
        CGRect(
            x: canvas.minX * zoom - offset.x,
            y: canvas.minY * zoom - offset.y,
            width: canvas.width * zoom,
            height: canvas.height * zoom
        )
    }

    func visibleArea(_ size: CGSize) -> CGRect {
        CGRect(origin: canvasPoint(.zero), size: CGSize(width: size.width / zoom, height: size.height / zoom))
    }

    static func fitting(_ frames: [CGRect], in screen: CGRect) -> Viewport {
        let area = frames.reduce(CGRect.null) { $0.union($1) }
        guard !area.isNull, area.width > 0, area.height > 0 else { return Viewport() }
        let scale = min(screen.width / area.width, screen.height / area.height, 1)
        let zoom = max(scale, zoomRange.lowerBound)
        return Viewport(
            offset: CGPoint(x: area.midX * zoom - screen.midX, y: area.midY * zoom - screen.midY),
            zoom: zoom
        )
    }
}

enum Corner: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight

    private static let widthRange: ClosedRange<CGFloat> = 120...600
    private static let heightRange: ClosedRange<CGFloat> = 100...800

    private var isLeft: Bool { self == .topLeft || self == .bottomLeft }
    private var isTop: Bool { self == .topLeft || self == .topRight }

    func point(in rect: CGRect) -> CGPoint {
        CGPoint(x: isLeft ? rect.minX : rect.maxX, y: isTop ? rect.minY : rect.maxY)
    }

    func resize(_ frame: CGRect, by translation: CGSize) -> CGRect {
        let width = (frame.width + (isLeft ? -translation.width : translation.width)).clamped(to: Self.widthRange)
        let height = (frame.height + (isTop ? -translation.height : translation.height)).clamped(to: Self.heightRange)
        return CGRect(
            x: isLeft ? frame.maxX - width : frame.minX,
            y: isTop ? frame.maxY - height : frame.minY,
            width: width,
            height: height
        )
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
