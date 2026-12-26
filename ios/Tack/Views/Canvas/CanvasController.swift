import SwiftUI

/// Owns the canvas viewport and turns touches into pans, zooms, taps, moves, and resizes.
@Observable
final class CanvasController: NSObject {
    private struct Drag {
        let id: String
        let corner: Corner?
        let startFrame: CGRect
        let startPoint: CGPoint
        let startFinger: CGPoint
    }

    private(set) var viewport = Viewport()
    private(set) var renderedArea = CGRect.null
    private(set) var selectedID: String?
    private(set) var activeID: String?
    private(set) var activeFrame = CGRect.zero
    private(set) var isMoving = false

    @ObservationIgnored var canEdit = false
    @ObservationIgnored var onOpen: (String) -> Void = { _ in }
    @ObservationIgnored var onTapPending: (PendingAdd) -> Void = { _ in }

    @ObservationIgnored private let model: BoardModel
    @ObservationIgnored private var size = CGSize.zero
    @ObservationIgnored private var safeArea = EdgeInsets()
    @ObservationIgnored private var isOpen = false
    @ObservationIgnored private var drag: Drag?
    @ObservationIgnored private var touchDown = CGPoint.zero
    @ObservationIgnored private var finger = CGPoint.zero
    @ObservationIgnored private var edgeScroll: CADisplayLink?
    @ObservationIgnored private let zoomedView = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
    @ObservationIgnored private lazy var hold = UILongPressGestureRecognizer(target: self, action: #selector(dragged))
    @ObservationIgnored private lazy var grab = UIPanGestureRecognizer(target: self, action: #selector(dragged))
    @ObservationIgnored private(set) lazy var scrollView = makeScrollView()

    private static let holdSeconds: TimeInterval = 0.2
    private static let handleReach: CGFloat = 24
    private static let edgeWidth: CGFloat = 60
    private static let edgeScrollMinimumTravel: CGFloat = 10
    private static let edgeScrollPointsPerSecond: CGFloat = 700
    private static let unbounded: CGFloat = 1_000_000

    init(model: BoardModel) {
        self.model = model
    }

    // MARK: Viewport

    var center: CGPoint {
        let screen = safeScreen
        return viewport.canvasPoint(CGPoint(x: screen.midX, y: screen.midY))
    }

    func layout(size: CGSize, safeArea: EdgeInsets) {
        self.size = size
        self.safeArea = safeArea
        updateViewport()
        openIfNeeded()
    }

    func openIfNeeded() {
        guard !isOpen, size != .zero, model.phase == .loaded else { return }
        isOpen = true
        let items = model.visibleItems
        if let saved = savedViewport,
           items.isEmpty || items.contains(where: { $0.frame.intersects(saved.visibleArea(size)) }) {
            show(saved)
        } else {
            showEverything()
        }
    }

    func showEverything() {
        let frames = model.visibleItems.map(\.hitFrame) + model.pendingAdds.map(\.frame)
        show(.fitting(frames, in: safeScreen.insetBy(dx: 24, dy: 24)))
        saveViewport()
    }

    func deselect() {
        selectedID = nil
    }

    private var safeScreen: CGRect {
        CGRect(
            x: safeArea.leading,
            y: safeArea.top,
            width: size.width - safeArea.leading - safeArea.trailing,
            height: size.height - safeArea.top - safeArea.bottom
        )
    }

    private func show(_ target: Viewport) {
        scrollView.zoomScale = target.zoom
        scrollView.contentOffset = target.offset
        updateViewport()
    }

    private func updateViewport() {
        viewport = Viewport(offset: scrollView.contentOffset, zoom: scrollView.zoomScale)
        let visible = viewport.visibleArea(size)
        if !renderedArea.contains(visible) || renderedArea.width > visible.width * 6 {
            renderedArea = visible.insetBy(dx: -visible.width, dy: -visible.height)
        }
    }

    private var storageKey: String { "canvasView:\(model.boardID)" }

    private var savedViewport: Viewport? {
        UserDefaults.standard.data(forKey: storageKey).flatMap { try? JSONDecoder().decode(Viewport.self, from: $0) }
    }

    private func saveViewport() {
        UserDefaults.standard.set(try? JSONEncoder().encode(viewport), forKey: storageKey)
    }

    // MARK: Hit testing

    private func item(at screen: CGPoint) -> BoardItem? {
        let point = viewport.canvasPoint(screen)
        return model.visibleItems.enumerated()
            .filter { $0.element.hitFrame.contains(point) }
            .max { ($0.element.zIndex, $0.offset) < ($1.element.zIndex, $1.offset) }?
            .element
    }

    private func handle(at screen: CGPoint) -> Corner? {
        guard let selectedID, let item = model.item(selectedID) else { return nil }
        let rect = viewport.screenRect(item.frame)
        return Corner.allCases
            .map { (corner: $0, distance: hypot($0.point(in: rect).x - screen.x, $0.point(in: rect).y - screen.y)) }
            .filter { $0.distance <= Self.handleReach }
            .min { $0.distance < $1.distance }?
            .corner
    }

    private func isOnSelection(_ screen: CGPoint) -> Bool {
        guard let selectedID, let item = model.item(selectedID) else { return false }
        return item.hitFrame.contains(viewport.canvasPoint(screen)) || handle(at: screen) != nil
    }

    private func screenPoint(_ recognizer: UIGestureRecognizer) -> CGPoint {
        screenPoint(recognizer.location(in: scrollView))
    }

    private func screenPoint(_ content: CGPoint) -> CGPoint {
        CGPoint(x: content.x - scrollView.contentOffset.x, y: content.y - scrollView.contentOffset.y)
    }

    // MARK: Gestures

    private func makeScrollView() -> UIScrollView {
        let view = UIScrollView()
        view.delegate = self
        view.addSubview(zoomedView)
        view.contentSize = zoomedView.bounds.size
        view.contentInset = UIEdgeInsets(
            top: Self.unbounded, left: Self.unbounded, bottom: Self.unbounded, right: Self.unbounded
        )
        view.contentInsetAdjustmentBehavior = .never
        view.minimumZoomScale = Viewport.zoomRange.lowerBound
        view.maximumZoomScale = Viewport.zoomRange.upperBound
        view.showsHorizontalScrollIndicator = false
        view.showsVerticalScrollIndicator = false
        view.scrollsToTop = false
        view.isAccessibilityElement = false

        hold.minimumPressDuration = Self.holdSeconds
        hold.delegate = self
        grab.maximumNumberOfTouches = 1
        grab.delegate = self
        view.addGestureRecognizer(hold)
        view.addGestureRecognizer(grab)
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        view.panGestureRecognizer.require(toFail: grab)
        return view
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        let point = screenPoint(recognizer)
        if handle(at: point) != nil { return }
        deselect()
        if let item = item(at: point) {
            onOpen(item.id)
        } else if let pending = model.pendingAdds.last(where: { $0.frame.contains(viewport.canvasPoint(point)) }) {
            onTapPending(pending)
        }
    }

    @objc private func dragged(_ recognizer: UIGestureRecognizer) {
        finger = screenPoint(recognizer)
        switch recognizer.state {
        case .began:
            if recognizer == hold {
                selectedID = item(at: finger)?.id
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                beginDrag(from: finger, corner: nil)
            } else {
                beginDrag(from: touchDown, corner: handle(at: touchDown))
                updateDrag()
            }
        case .changed:
            updateDrag()
        case .ended:
            updateDrag()
            endDrag(saving: true)
        default:
            endDrag(saving: false)
        }
    }

    private func beginDrag(from screen: CGPoint, corner: Corner?) {
        guard let selectedID, let item = model.item(selectedID) else { return }
        drag = Drag(
            id: item.id,
            corner: corner,
            startFrame: item.frame,
            startPoint: viewport.canvasPoint(screen),
            startFinger: screen
        )
        activeFrame = item.frame
        activeID = item.id
        isMoving = corner == nil
        let link = CADisplayLink(target: self, selector: #selector(scrollNearEdge))
        link.add(to: .main, forMode: .common)
        edgeScroll = link
    }

    private func updateDrag() {
        guard let drag else { return }
        let point = viewport.canvasPoint(finger)
        let translation = CGSize(width: point.x - drag.startPoint.x, height: point.y - drag.startPoint.y)
        activeFrame = drag.corner?.resize(drag.startFrame, by: translation)
            ?? drag.startFrame.offsetBy(dx: translation.width, dy: translation.height)
    }

    private func endDrag(saving: Bool) {
        edgeScroll?.invalidate()
        edgeScroll = nil
        if saving, let drag, activeFrame != drag.startFrame {
            model.place(drag.id, in: activeFrame)
            saveViewport()
        }
        drag = nil
        activeID = nil
        isMoving = false
    }

    @objc private func scrollNearEdge(_ link: CADisplayLink) {
        guard let drag, isMoving else { return }
        func push(_ position: CGFloat, from start: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            let past = position < low + Self.edgeWidth
                ? position - (low + Self.edgeWidth)
                : max(position - (high - Self.edgeWidth), 0)
            let isHeadingToEdge = past * (position - start) > 0 && abs(position - start) > Self.edgeScrollMinimumTravel
            return isHeadingToEdge ? (past / Self.edgeWidth).clamped(to: -1...1) : 0
        }
        let screen = safeScreen
        let direction = CGPoint(
            x: push(finger.x, from: drag.startFinger.x, screen.minX, screen.maxX),
            y: push(finger.y, from: drag.startFinger.y, screen.minY, screen.maxY)
        )
        guard direction != .zero else { return }
        let step = Self.edgeScrollPointsPerSecond * (link.targetTimestamp - link.timestamp)
        scrollView.contentOffset.x += direction.x * step
        scrollView.contentOffset.y += direction.y * step
        updateDrag()
    }
}

extension CanvasController: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard canEdit else { return false }
        let point = screenPoint(touch.location(in: scrollView))
        let isOnSelection = isOnSelection(point)
        if recognizer == grab {
            if isOnSelection { touchDown = point }
            return isOnSelection
        }
        return !isOnSelection && item(at: point) != nil
    }
}

extension CanvasController: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { zoomedView }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { updateViewport() }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { updateViewport() }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) {
        if !willDecelerate { saveViewport() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { saveViewport() }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        saveViewport()
    }
}
