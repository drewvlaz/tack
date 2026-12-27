import SwiftUI

struct BoardCanvas: View {
    let model: BoardModel
    let canvas: CanvasController
    let canEdit: Bool
    let transition: Namespace.ID
    let onOpen: (String) -> Void
    let onTapPending: (PendingAdd) -> Void

    var body: some View {
        GeometryReader { geometry in
            let safeArea = geometry.safeAreaInsets
            let size = CGSize(
                width: geometry.size.width + safeArea.leading + safeArea.trailing,
                height: geometry.size.height + safeArea.top + safeArea.bottom
            )
            ZStack(alignment: .topLeading) {
                CanvasBackground(canvas: canvas, size: size)
                CanvasLayer(
                    canvas: canvas,
                    cards: CanvasCards(
                        model: model,
                        canvas: canvas,
                        canEdit: canEdit,
                        transition: transition,
                        onOpen: onOpen,
                        onTapPending: onTapPending
                    )
                )
                .opacity(canvas.isOpen ? 1 : 0)
                .animation(Theme.boardFade, value: canvas.isOpen)
                SelectionOutline(model: model, canvas: canvas)
                CanvasSurface(canvas: canvas, canEdit: canEdit, onOpen: onOpen, onTapPending: onTapPending)
                    .accessibilityHidden(true)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
            .ignoresSafeArea()
            .onChange(of: size, initial: true) { canvas.layout(size: size, safeArea: safeArea) }
            .onChange(of: model.phase) { canvas.openIfNeeded() }
        }
        .ignoresSafeArea(.keyboard)
    }
}

private struct CanvasSurface: UIViewRepresentable {
    let canvas: CanvasController
    let canEdit: Bool
    let onOpen: (String) -> Void
    let onTapPending: (PendingAdd) -> Void

    func makeUIView(context: Context) -> UIScrollView { canvas.scrollView }

    func updateUIView(_ view: UIScrollView, context: Context) {
        canvas.canEdit = canEdit
        canvas.onOpen = onOpen
        canvas.onTapPending = onTapPending
    }
}

private struct CanvasBackground: View {
    let canvas: CanvasController
    let size: CGSize

    var body: some View {
        let viewport = canvas.viewport
        let spacing = Theme.dotSpacing * viewport.zoom
        DotGrid()
            .frame(width: size.width / viewport.zoom + Theme.dotSpacing * 2, height: size.height / viewport.zoom + Theme.dotSpacing * 2)
            .scaleEffect(viewport.zoom, anchor: .topLeading)
            .offset(x: -phase(viewport.offset.x, spacing), y: -phase(viewport.offset.y, spacing))
            .animation(nil, value: canvas.isOpen)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func phase(_ offset: CGFloat, _ spacing: CGFloat) -> CGFloat {
        offset - (offset / spacing).rounded(.down) * spacing
    }
}

private struct CanvasLayer: View {
    let canvas: CanvasController
    let cards: CanvasCards

    var body: some View {
        let viewport = canvas.viewport
        Color.clear.overlay(alignment: .topLeading) {
            cards
                .scaleEffect(viewport.zoom, anchor: .topLeading)
                .offset(x: -viewport.offset.x, y: -viewport.offset.y)
                .animation(nil, value: canvas.isOpen)
        }
    }
}

private struct CanvasCards: View {
    let model: BoardModel
    let canvas: CanvasController
    let canEdit: Bool
    let transition: Namespace.ID
    let onOpen: (String) -> Void
    let onTapPending: (PendingAdd) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(model.pendingAdds) { pending in
                PendingCard(pending: pending)
                    .frame(width: pending.frame.width, height: pending.frame.height)
                    .offset(x: pending.frame.minX, y: pending.frame.minY)
                    .accessibilityAction { onTapPending(pending) }
                    .zIndex(-1)
            }
            ForEach(model.visibleItems.filter { $0.frame.intersects(canvas.renderedArea) || $0.id == canvas.activeID }) { item in
                PlacedCard(
                    item: item, model: model, canvas: canvas, canEdit: canEdit, transition: transition, onOpen: onOpen
                )
            }
        }
    }
}

private struct PlacedCard: View {
    let item: BoardItem
    let model: BoardModel
    let canvas: CanvasController
    let canEdit: Bool
    let transition: Namespace.ID
    let onOpen: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let nudges: [(name: LocalizedStringKey, x: CGFloat, y: CGFloat)] = [
        ("Move up", 0, -48), ("Move down", 0, 48), ("Move left", -48, 0), ("Move right", 48, 0),
    ]

    var body: some View {
        let isActive = canvas.activeID == item.id
        let isLifted = isActive && canvas.isMoving
        let frame = isActive ? canvas.activeFrame : item.frame
        ItemCard(item: item, size: frame.size, transition: transition)
            .shadow(color: .black.opacity(isLifted ? 0.2 : 0), radius: 16, y: 10)
            .scaleEffect(isLifted && !reduceMotion ? 1.04 : 1)
            .animation(Theme.cardSpring, value: isLifted)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.displayTitle)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("item-\(item.id)")
            .accessibilityAction { onOpen(item.id) }
            .accessibilityActions {
                if canEdit {
                    ForEach(Self.nudges.indices, id: \.self) { index in
                        let nudge = Self.nudges[index]
                        Button(nudge.name) { model.place(item.id, in: item.frame.offsetBy(dx: nudge.x, dy: nudge.y)) }
                    }
                }
            }
            .offset(x: frame.minX, y: frame.minY)
            .animation(isActive || reduceMotion ? nil : Theme.cardSpring, value: frame)
            .zIndex(isActive ? .greatestFiniteMagnitude : item.zIndex)
    }
}

private struct PendingCard: View {
    let pending: PendingAdd

    var body: some View {
        Group {
            if let error = pending.error {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle").font(.title2)
                    Text("Couldn’t add this link").font(.subheadline.weight(.medium))
                    Text(error).font(.caption)
                    Text("Tap for options").font(.caption.weight(.medium)).foregroundStyle(Theme.fg)
                }
                .foregroundStyle(Theme.fgMuted)
                .multilineTextAlignment(.center)
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.surfaceMuted)
            } else {
                Pulse()
            }
        }
        .clipShape(.rect(cornerRadius: Theme.Radius.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pending.error == nil ? "Adding \(pending.url)" : "Couldn’t add \(pending.url)")
        .accessibilityIdentifier("pending")
    }
}

private struct SelectionOutline: View {
    let model: BoardModel
    let canvas: CanvasController

    var body: some View {
        if let id = canvas.selectedID, !canvas.isMoving, let item = model.item(id) {
            let rect = canvas.viewport.screenRect(canvas.activeID == id ? canvas.activeFrame : item.frame)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: Theme.Radius.card * canvas.viewport.zoom + 3)
                    .strokeBorder(Theme.fg.opacity(0.7), lineWidth: 2)
                    .frame(width: rect.width + 8, height: rect.height + 8)
                    .offset(x: rect.minX - 4, y: rect.minY - 4)
                ForEach(Corner.allCases, id: \.self) { corner in
                    Circle()
                        .fill(Theme.fg)
                        .stroke(Theme.surface, lineWidth: 2)
                        .frame(width: 14, height: 14)
                        .offset(x: corner.point(in: rect).x - 7, y: corner.point(in: rect).y - 7)
                }
            }
            .accessibilityHidden(true)
        }
    }
}
