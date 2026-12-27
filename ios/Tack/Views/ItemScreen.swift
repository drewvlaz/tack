import SwiftUI

struct ItemScreen: View {
    let itemID: String
    let model: BoardModel
    let canEdit: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var confirmsTrash = false

    var body: some View {
        ZStack {
            if let item = model.item(itemID) {
                ScrollView {
                    switch item.content {
                    case .product(let product):
                        ProductDetails(item: item, product: product, model: model, canEdit: canEdit)
                    case .text(let text):
                        Text(text.textContent)
                            .font(.title3)
                            .foregroundStyle(text.color)
                            .multilineTextAlignment(text.alignment)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: text.frameAlignment)
                            .padding(24)
                        TagSection(item: item, model: model, canEdit: canEdit)
                    case .unsupported:
                        EmptyView()
                    }
                }
                .toolbar { toolbar(item) }
                .sheet(isPresented: $isEditing) {
                    Group {
                        if let product = item.product {
                            ProductEditor(itemID: itemID, product: product, model: model)
                        } else {
                            NoteSheet(title: "Edit note", content: item.text?.textContent ?? "") {
                                try await model.updateText(itemID, content: $0)
                            }
                        }
                    }
                    .modifier(ToastOverlay())
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: model.item(itemID) == nil) { _, isGone in
            if isGone { dismiss() }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ item: BoardItem) -> some ToolbarContent {
        if canEdit {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit", systemImage: "pencil") { isEditing = true }
            }
            ToolbarItem(placement: .topBarTrailing) {
                let isRefreshing = model.refreshingIDs.contains(itemID)
                Menu {
                    if item.product != nil {
                        Button(
                            isRefreshing ? "Refreshing…" : "Refresh from product page",
                            systemImage: "arrow.clockwise"
                        ) {
                            Task { await model.refresh(itemID) }
                        }
                        .disabled(isRefreshing)
                    }
                    Button("Move to Trash", systemImage: "trash", role: .destructive) {
                        confirmsTrash = true
                    }
                } label: {
                    if isRefreshing {
                        ProgressView()
                    } else {
                        Label("More", systemImage: "ellipsis")
                    }
                }
                .confirmationDialog("Move to Trash?", isPresented: $confirmsTrash, titleVisibility: .visible) {
                    Button("Move to Trash", role: .destructive) {
                        Task { await model.moveToTrash(itemID) }
                    }
                } message: {
                    Text("You can restore it later from Trash.")
                }
            }
        }
    }
}

private struct ProductDetails: View {
    let item: BoardItem
    let product: Product
    let model: BoardModel
    let canEdit: Bool

    @State private var showsDetails = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ImagePager(item: item, images: product.images, model: model, canEdit: canEdit)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if let brand = product.brand {
                        Eyebrow(text: brand)
                    }
                    Spacer()
                    if !product.overriddenFields.isEmpty {
                        Eyebrow(text: "Edited")
                    }
                }
                if let title = product.title {
                    Text(title)
                        .font(.title2.weight(.medium))
                        .foregroundStyle(Theme.fg)
                        .accessibilityAddTraits(.isHeader)
                }
                if let price = product.formattedPrice {
                    Text(price)
                        .monospacedDigit()
                        .foregroundStyle(Theme.fg)
                }
                if let url = URL(string: product.sourceUrl), let host = product.sourceHost {
                    Link(destination: url) {
                        Label("View on \(host)", systemImage: "arrow.up.right")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 12)
                }
            }
            .padding(24)

            if let description = product.description {
                Divider().overlay(Theme.border).padding(.horizontal, 24)
                Text(description)
                    .font(.subheadline)
                    .lineSpacing(4)
                    .foregroundStyle(Theme.fgMuted)
                    .textSelection(.enabled)
                    .padding(24)
            }

            Divider().overlay(Theme.border).padding(.horizontal, 24)
            TagSection(item: item, model: model, canEdit: canEdit)

            if !product.details.isEmpty {
                Divider().overlay(Theme.border).padding(.horizontal, 24)
                DisclosureGroup(isExpanded: $showsDetails) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(product.details.enumerated()), id: \.offset) { _, detail in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(detail.label).foregroundStyle(Theme.fg)
                                Text(detail.value).foregroundStyle(Theme.fgMuted)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)
                } label: {
                    Eyebrow(text: "Details").frame(minHeight: 44)
                }
                .tint(Theme.fgMuted)
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
            }

            let wasRefreshed = item.updatedAt.timeIntervalSince(item.addedAt) > 60
            Text("\(wasRefreshed ? "Updated" : "Added") \((wasRefreshed ? item.updatedAt : item.addedAt).formatted(.relative(presentation: .named)))")
                .font(.caption)
                .foregroundStyle(Theme.fgMuted)
                .padding(24)
        }
    }
}

private struct ImagePager: View {
    let item: BoardItem
    let images: [BoardImage]
    let model: BoardModel
    let canEdit: Bool

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleID: String?

    private var index: Int {
        images.firstIndex { $0.id == visibleID } ?? 0
    }

    var body: some View {
        if images.isEmpty {
            RemoteImage(image: nil).aspectRatio(1.4, contentMode: .fit)
        } else {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(Array(images.enumerated()), id: \.element.id) { position, image in
                        RemoteImage(image: image, contentMode: .fit, size: .full, offersRetry: true)
                            .containerRelativeFrame(.horizontal)
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isImage)
                            .accessibilityLabel("\(item.displayTitle), image \(position + 1) of \(images.count)")
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $visibleID)
            .scrollIndicators(.hidden)
            .aspectRatio(0.8, contentMode: .fit)
            .task(id: images.map(\.url)) {
                await app.images.prefetch(images, size: .full)
            }

            if images.count > 1 {
                ThumbnailStrip(images: images, selectedID: images[index].id) { id in
                    withAnimation(reduceMotion ? nil : Theme.panelSpring) { visibleID = id }
                }
            }

            HStack(spacing: 20) {
                if images.count > 1 {
                    Eyebrow(text: "\(index + 1) / \(images.count)")
                        .monospacedDigit()
                }
                Spacer()
                if canEdit {
                    let image = images[index]
                    Button("Rotate", systemImage: "rotate.right") {
                        Task { await model.rotate(item.id, imageID: image.id) }
                    }
                    if images.count > 1 {
                        if index == 0 {
                            Text("Cover")
                        } else {
                            Button("Set as cover") {
                                Task {
                                    await model.setCover(item.id, imageID: image.id)
                                }
                            }
                        }
                    }
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(Theme.fgMuted)
            .frame(minHeight: 44)
            .padding(.horizontal, 24)
            .padding(.top, 4)
        }
    }
}

private struct ThumbnailStrip: View {
    let images: [BoardImage]
    let selectedID: String
    let onSelect: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Array(images.enumerated()), id: \.element.id) { position, image in
                        let isSelected = image.id == selectedID
                        Button { onSelect(image.id) } label: {
                            RemoteImage(image: image, size: .thumbnail)
                                .frame(width: 56, height: 56)
                                .clipShape(.rect(cornerRadius: Theme.Radius.md))
                                .opacity(isSelected ? 1 : 0.6)
                                .overlay {
                                    RoundedRectangle(cornerRadius: Theme.Radius.md)
                                        .strokeBorder(isSelected ? Theme.fg : Theme.border, lineWidth: isSelected ? 2 : 1)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Show image \(position + 1) of \(images.count)")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 24)
            }
            .scrollIndicators(.hidden)
            .padding(.top, 12)
            .onChange(of: selectedID) {
                withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(selectedID, anchor: .center) }
            }
        }
    }
}
