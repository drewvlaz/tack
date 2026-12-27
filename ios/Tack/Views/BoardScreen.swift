import SwiftUI

struct BoardScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsBoards = false
    @State private var wasInBackground = false

    var body: some View {
        Group {
            if let board = app.boards.active {
                BoardView(board: board, model: app.boards.model(for: board), showsBoards: $showsBoards)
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
        .task {
            await app.boards.load()
            await app.boards.finishShares()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                wasInBackground = true
            } else if phase == .active, wasInBackground {
                wasInBackground = false
                app.images.retryFailed()
                Task {
                    await app.boards.reload()
                    await app.boards.finishShares()
                }
            }
        }
    }
}

private struct BoardView: View {
    private struct Polling: Hashable {
        let boardID: String
        let scenePhase: ScenePhase
    }

    let board: Board
    let model: BoardModel
    @Binding var showsBoards: Bool

    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [String] = []
    @State private var showsTrash = false
    @Namespace private var zoom

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                BoardContent(board: board, model: model, transition: zoom, onOpen: { path = [$0] })
                    .id(board.id)
                    .transition(.opacity)
            }
            .animation(Theme.boardFade, value: board.id)
            .background(Theme.surface)
            .toolbar { toolbar }
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { id in
                ItemScreen(itemID: id, model: model, canEdit: board.role.canEdit)
                    .navigationTransition(.zoom(sourceID: id, in: zoom))
            }
        }
        .sheet(isPresented: $showsTrash) {
            TrashSheet(model: model)
                .modifier(ToastOverlay())
        }
        .onChange(of: board.id) { path = [] }
        .task(id: board.id) { await model.load() }
        .task(id: Polling(boardID: board.id, scenePhase: scenePhase)) {
            if scenePhase == .active {
                await model.poll()
            }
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
                Button("Trash", systemImage: "trash") { showsTrash = true }
            }
        }
    }
}

private struct BoardContent: View {
    private enum Sheet: String, Identifiable {
        case addLink, addNote
        var id: String { rawValue }
    }

    let board: Board
    let model: BoardModel
    let transition: Namespace.ID
    let onOpen: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var canvas: CanvasController
    @State private var sheet: Sheet?
    @State private var failedAdd: PendingAdd?

    init(board: Board, model: BoardModel, transition: Namespace.ID, onOpen: @escaping (String) -> Void) {
        self.board = board
        self.model = model
        self.transition = transition
        self.onOpen = onOpen
        _canvas = State(initialValue: CanvasController(model: model))
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) { bottomButtons }
            .animation(Theme.boardFade, value: model.phase)
            .sheet(item: $sheet) { sheet in
                Group {
                    switch sheet {
                    case .addLink:
                        AddLinkSheet { url in
                            let center = canvas.center
                            Task { await model.addProduct(url: url, near: center) }
                        }
                    case .addNote:
                        NoteSheet(title: "Add note") { try await model.addText($0, near: canvas.center) }
                    }
                }
                .modifier(ToastOverlay())
            }
            .confirmationDialog(
                "Couldn’t add this link",
                isPresented: $failedAdd.isPresent,
                titleVisibility: .visible,
                presenting: failedAdd
            ) { pending in
                Button("Try again") { Task { await model.retryAdding(pending) } }
                Button("Remove", role: .destructive) { model.discard(pending) }
            } message: { pending in
                Text(pending.url)
            }
    }

    @ViewBuilder
    private var content: some View {
        if case .failed(let message) = model.phase {
            LoadFailure(message: message) { await model.load() }
        } else {
            BoardCanvas(
                model: model,
                canvas: canvas,
                canEdit: board.role.canEdit,
                transition: transition,
                onOpen: onOpen,
                onTapPending: { if $0.error != nil { failedAdd = $0 } }
            )
            .overlay {
                if model.phase == .loading {
                    ProgressView()
                } else if model.visibleItems.isEmpty, model.pendingAdds.isEmpty {
                    Text(board.role.canEdit ? "Nothing here yet. Tap + to add a product link." : "Nothing here yet.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.fgMuted)
                        .multilineTextAlignment(.center)
                        .padding(40)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    @ViewBuilder
    private var bottomButtons: some View {
        if model.phase == .loaded {
            HStack(spacing: 12) {
                Button("Show everything", systemImage: "arrow.up.left.and.arrow.down.right") {
                    withAnimation(reduceMotion ? nil : Theme.panelSpring) { canvas.showEverything() }
                }
                .buttonStyle(CanvasButtonStyle())
                Spacer()
                if board.role.canEdit {
                    Button("Add note", systemImage: "textformat") { sheet = .addNote }
                        .buttonStyle(CanvasButtonStyle())
                    Button("Add product link", systemImage: "plus") { sheet = .addLink }
                        .buttonStyle(CanvasButtonStyle(isProminent: true))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }
}

private struct CanvasButtonStyle: ButtonStyle {
    var isProminent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(isProminent ? .title3.weight(.medium) : .body)
            .frame(width: isProminent ? 56 : 48, height: isProminent ? 56 : 48)
            .foregroundStyle(isProminent ? Theme.surface : Theme.fg)
            .background(isProminent ? Theme.fg : Theme.surfaceRaised, in: .circle)
            .overlay { if !isProminent { Circle().strokeBorder(Theme.border) } }
            .contentShape(.circle)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }
}
