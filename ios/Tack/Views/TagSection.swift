import SwiftUI

struct TagSection: View {
    let item: BoardItem
    let model: BoardModel
    let canEdit: Bool

    @State private var draft = ""
    @State private var boardTags: [String] = []
    @State private var error: String?
    @FocusState private var isFocused: Bool

    private var suggestions: [String] {
        let query = BoardModel.normalizeTag(draft)
        return boardTags
            .filter { !item.tags.contains($0) && (query.isEmpty || $0.contains(query)) }
            .prefix(8)
            .map(\.self)
    }

    var body: some View {
        if canEdit || !item.tags.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Eyebrow(text: "Tags")
                if !item.tags.isEmpty {
                    FlowLayout(spacing: 8) {
                        ForEach(item.tags, id: \.self) { tag in
                            if canEdit {
                                Button {
                                    Task { await model.removeTag(tag, from: item.id) }
                                } label: {
                                    TagChip(name: tag, systemImage: "xmark")
                                }
                                .accessibilityLabel("Remove tag \(tag)")
                            } else {
                                TagChip(name: tag, systemImage: nil)
                            }
                        }
                    }
                }
                if canEdit {
                    TextField("Add tag…", text: $draft)
                        .font(.subheadline)
                        .textInputAutocapitalization(.never)
                        .submitLabel(.done)
                        .focused($isFocused)
                        .onSubmit {
                            add(draft)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Theme.surfaceRaised, in: .capsule)
                        .overlay { Capsule().strokeBorder(Theme.border) }
                    if let error {
                        ErrorText(message: error)
                    }
                    if isFocused, !suggestions.isEmpty {
                        FlowLayout(spacing: 8) {
                            ForEach(suggestions, id: \.self) { tag in
                                Button { add(tag) } label: {
                                    TagChip(name: tag, systemImage: "plus")
                                }
                                .accessibilityLabel("Add tag \(tag)")
                            }
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .task(id: isFocused) {
                if isFocused { boardTags = await model.tagNames() }
            }
        }
    }

    private func add(_ name: String) {
        guard BoardModel.normalizeTag(name).utf16.count <= 64 else {
            error = "Tags can be up to 64 characters."
            return
        }
        error = nil
        draft = ""
        Task { await model.addTag(name, to: item.id) }
    }
}

private struct TagChip: View {
    let name: String
    let systemImage: String?

    var body: some View {
        HStack(spacing: 6) {
            Text(name)
            if let systemImage {
                Image(systemName: systemImage).font(.caption2)
            }
        }
        .font(.footnote)
        .foregroundStyle(Theme.fgMuted)
        .padding(.horizontal, 12)
        .frame(minHeight: 36)
        .background(Theme.surfaceRaised, in: .capsule)
        .overlay { Capsule().strokeBorder(Theme.border) }
        .contentShape(.capsule)
    }
}

struct FlowLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let frames = frames(in: width, subviews)
        return CGSize(
            width: proposal.width ?? frames.map(\.maxX).max() ?? 0,
            height: frames.map(\.maxY).max() ?? 0
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func frames(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        var origin = CGPoint.zero
        var rowHeight: CGFloat = 0
        return subviews.map { subview in
            var size = subview.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if origin.x > 0, origin.x + size.width > width {
                origin = CGPoint(x: 0, y: origin.y + rowHeight + spacing)
                rowHeight = 0
            }
            defer {
                origin.x += size.width + spacing
                rowHeight = max(rowHeight, size.height)
            }
            return CGRect(origin: origin, size: size)
        }
    }
}
