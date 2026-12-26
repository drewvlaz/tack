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
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                wasInBackground = true
            } else if phase == .active, wasInBackground {
                wasInBackground = false
                Task { await app.boards.reload() }
            }
        }
    }
}

private struct BoardView: View {
    private enum Sheet: String, Identifiable {
        case addLink, addNote, trash
        var id: String { rawValue }
    }

    let board: Board
    let model: BoardModel
    @Binding var showsBoards: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var canvas: CanvasController
    @State private var path: [String] = []
    @State private var sheet: Sheet?
    @State private var failedAdd: PendingAdd?
    @Namespace private var zoom

    init(board: Board, model: BoardModel, showsBoards: Binding<Bool>) {
        self.board = board
        self.model = model
        _showsBoards = showsBoards
        _canvas = State(initialValue: CanvasController(model: model))
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.surface)
                .toolbar { toolbar }
                .navigationBarTitleDisplayMode(.inline)
                .overlay(alignment: .bottom) { bottomButtons }
                .navigationDestination(for: String.self) { id in
                    ItemScreen(itemID: id, model: model, canEdit: board.role.canEdit)
                        .navigationTransition(.zoom(sourceID: id, in: zoom))
                }
        }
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
                case .trash:
                    TrashSheet(model: model)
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
        .task { await model.load() }
        .task(id: scenePhase) {
            if scenePhase == .active {
                await model.poll()
            }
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
                transition: zoom,
                onOpen: { path = [$0] },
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
