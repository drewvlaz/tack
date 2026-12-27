import Foundation

enum LoadPhase: Equatable {
    case loading
    case loaded
    case failed(String)
}

@Observable
final class BoardList {
    private(set) var boards: [Board] = []
    private(set) var phase = LoadPhase.loading
    private(set) var activeID: String? = SharedStorage.defaults.string(forKey: SharedStorage.activeBoardKey)

    private static let resendAfterSeconds = pageReadTimeoutSeconds + 60
    @ObservationIgnored private var isFinishingShares = false
    @ObservationIgnored private var models: [String: BoardModel] = [:]
    private let api: APIClient
    private let showMessage: (String) -> Void

    init(api: APIClient, showMessage: @escaping (String) -> Void) {
        self.api = api
        self.showMessage = showMessage
    }

    var active: Board? {
        boards.first { $0.id == activeID }
    }

    func model(for board: Board) -> BoardModel {
        if let model = models[board.id] {
            return model
        }
        let model = BoardModel(boardID: board.id, api: api, showMessage: showMessage)
        models[board.id] = model
        return model
    }

    func load() async {
        if phase != .loaded {
            phase = .loading
        }
        do {
            boards = try await api.boards()
            phase = .loaded
            selectFallbackIfNeeded()
        } catch {
            if isCancellation(error) { return }
            if phase == .loaded {
                showMessage(userMessage(for: error))
            } else {
                phase = .failed(userMessage(for: error))
            }
        }
    }

    func reload() async {
        async let list: Void = load()
        if let active {
            await model(for: active).load()
        }
        await list
    }

    func select(_ id: String) {
        activeID = id
        SharedStorage.defaults.set(id, forKey: SharedStorage.activeBoardKey)
        SharedStorage.defaults.removeObject(forKey: SharedStorage.lastSharedBoardKey)
    }

    /// Clears shared pages that reached their board and sends the others again.
    func finishShares(in outbox: ShareOutbox = ShareOutbox(), now: Date = .now) async {
        guard !isFinishingShares else { return }
        isFinishingShares = true
        defer { isFinishingShares = false }
        for entry in outbox.entries() {
            let page = entry.page
            let board = boards.first { $0.id == page.boardId }
            let name = page.title ?? page.url
            do {
                if try await api.items(boardID: page.boardId).contains(where: { $0.id == page.id }) {
                    outbox.remove(page)
                    if let board { showMessage("Added “\(name)” to \(board.name).") }
                } else if now.timeIntervalSince(entry.savedAt) > Self.resendAfterSeconds {
                    try await api.addSharedPage(page)
                    outbox.remove(page)
                }
            } catch let error as APIError where error.code != "UNAUTHORIZED" {
                outbox.remove(page)
                showMessage("Couldn’t add “\(name)”.")
                if let board {
                    await model(for: board).showFailedAdd(url: page.url)
                }
            } catch {
                return
            }
        }
    }

    func create(name: String) async -> Bool {
        await perform {
            let board = try await self.api.createBoard(name: name)
            self.boards.append(board)
            self.select(board.id)
        }
    }

    func rename(_ board: Board, to name: String) async {
        await perform {
            let renamed = try await self.api.renameBoard(id: board.id, name: name)
            if let index = self.boards.firstIndex(where: { $0.id == board.id }) {
                self.boards[index] = renamed
            }
        }
    }

    func delete(_ board: Board) async {
        await perform {
            try await self.api.deleteBoard(id: board.id)
            self.remove(board)
        }
    }

    func leave(_ board: Board) async {
        await perform {
            try await self.api.leaveBoard(id: board.id)
            self.remove(board)
        }
    }

    @discardableResult
    private func perform(_ operation: () async throws -> Void) async -> Bool {
        do {
            try await operation()
            return true
        } catch {
            showMessage(userMessage(for: error))
            return false
        }
    }

    private func remove(_ board: Board) {
        boards.removeAll { $0.id == board.id }
        models[board.id] = nil
        selectFallbackIfNeeded()
    }

    private func selectFallbackIfNeeded() {
        if active == nil, let first = boards.first {
            select(first.id)
        }
    }
}
