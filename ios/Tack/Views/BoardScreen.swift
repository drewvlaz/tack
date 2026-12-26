import SwiftUI

struct BoardScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsBoards = false

    var body: some View {
        Group {
            if let board = app.boards.active {
                BoardGrid(board: board, model: app.boards.model(for: board), showsBoards: $showsBoards)
                    .id(board.id)
            } else {
                switch app.boards.phase {
                case .loading:
                    ProgressView()
                case .failed(let message):
                    LoadFailure(message: message) { await app.boards.load() }
                case .loaded:
                    VStack(spacing: 16) {
                        Text("No boards yet.")
                            .foregroundStyle(Theme.fgMuted)
                        Button("New board") { showsBoards = true }
                            .buttonStyle(PrimaryButtonStyle())
                            .frame(maxWidth: 160)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showsBoards) {
            BoardsSheet()
                .modifier(ToastOverlay())
        }
        .task { await app.boards.load() }
        .onChange(of: scenePhase) { old, new in
            guard old == .background || old == .inactive, new == .active,
                  app.boards.phase == .loaded else { return }
            Task { await app.boards.load() }
        }
    }
}

private struct BoardGrid: View {
    private enum Sheet: String, Identifiable {
        case addLink, addNote, trash
        var id: String { rawValue }
    }

    let board: Board
    let model: BoardModel
    @Binding var showsBoards: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var path: [String] = []
    @State private var sheet: Sheet?
    @State private var wasInBackground = false
    @Namespace private var zoom

    var body: some View {
        NavigationStack(path: $path) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.surface)
                .toolbar { toolbar }
                .navigationBarTitleDisplayMode(.inline)
                .overlay(alignment: .bottomTrailing) { addButtons }
                .navigationDestination(for: String.self) { id in
                    ItemScreen(itemID: id, model: model, canEdit: board.role.canEdit)
                        .navigationTransition(.zoom(sourceID: id, in: zoom))
                }
        }
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .addLink: AddLinkSheet(model: model)
                case .addNote: NoteSheet(model: model, note: nil)
                case .trash: TrashSheet(model: model)
                }
            }
            .modifier(ToastOverlay())
        }
        .task {
            if model.phase != .loaded {
                await model.load()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                wasInBackground = true
            } else if phase == .active, wasInBackground {
                wasInBackground = false
                Task { await model.load() }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            grid(isLoading: true)
        case .failed(let message):
            LoadFailure(message: message) { await model.load() }
        case .loaded:
            grid(isLoading: false)
        }
    }

    private func grid(isLoading: Bool) -> some View {
        ScrollView {
            let items = model.newestFirst
            if !isLoading, items.isEmpty, model.pendingAdds.isEmpty {
                Text(board.role.canEdit ? "Nothing here yet. Tap + to add a product link." : "Nothing here yet.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.fgMuted)
                    .multilineTextAlignment(.center)
                    .padding(40)
                    .containerRelativeFrame([.horizontal, .vertical])
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(columns(items, isLoading: isLoading)) { column in
                        LazyVStack(spacing: 20) {
                            ForEach(column.tiles) { tile in
                                tileView(tile)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 96)
                .background(DotGrid())
                .animation(reduceMotion ? nil : Theme.cardSpring, value: items.map(\.id))
                .animation(reduceMotion ? nil : Theme.cardSpring, value: model.pendingAdds)
            }
        }
        .refreshable { await Task { await model.load() }.value }
        .accessibilityIdentifier("board")
    }

    private func columns(_ items: [BoardItem], isLoading: Bool) -> [MasonryColumn] {
        let tiles: [Tile] = isLoading
            ? (0..<6).map { .placeholder("loading-\($0)", label: "Loading") }
            : model.pendingAdds.map { .placeholder($0.id.uuidString, label: "Adding \($0.url)") }
                + items.map(Tile.item)
        return masonry(tiles, columnCount: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    @ViewBuilder
    private func tileView(_ tile: Tile) -> some View {
        switch tile {
        case .placeholder(_, let label):
            Pulse()
                .aspectRatio(Tile.placeholderAspect, contentMode: .fit)
                .clipShape(.rect(cornerRadius: Theme.Radius.card))
                .accessibilityElement()
                .accessibilityLabel(label)
        case .item(let item):
            Button {
                path = [item.id]
            } label: {
                ItemCard(item: item, zoom: zoom)
            }
            .buttonStyle(PressableCardStyle())
            .accessibilityIdentifier("item-\(item.id)")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Button {
                showsBoards = true
            } label: {
                HStack(spacing: 6) {
                    Text(board.name)
                        .font(.headline)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.fgMuted)
                }
                .foregroundStyle(Theme.fg)
                .frame(minHeight: 44)
            }
            .accessibilityLabel("\(board.name), switch board")
        }
        if board.role.canEdit {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Trash", systemImage: "trash") { sheet = .trash }
            }
        }
    }

    @ViewBuilder
    private var addButtons: some View {
        if board.role.canEdit, model.phase == .loaded {
            HStack(spacing: 12) {
                Button("Add note", systemImage: "textformat") { sheet = .addNote }
                    .frame(width: 48, height: 48)
                    .foregroundStyle(Theme.fg)
                    .background(Theme.surfaceRaised, in: .circle)
                    .overlay { Circle().strokeBorder(Theme.border) }
                Button("Add product link", systemImage: "plus") { sheet = .addLink }
                    .font(.title3.weight(.medium))
                    .frame(width: 56, height: 56)
                    .foregroundStyle(Theme.surface)
                    .background(Theme.fg, in: .circle)
            }
            .labelStyle(.iconOnly)
            .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
            .padding(.trailing, 20)
            .padding(.bottom, 8)
        }
    }
}
