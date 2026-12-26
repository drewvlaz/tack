import Foundation

struct PendingAdd: Identifiable, Equatable {
    let id = UUID()
    let url: String
}

@Observable
final class BoardModel {
    let boardID: String
    private(set) var items: [BoardItem] = []
    private(set) var pendingAdds: [PendingAdd] = []
    private(set) var refreshingIDs: Set<String> = []
    private(set) var phase = LoadPhase.loading

    private let api: APIClient
    private let showMessage: (String) -> Void
    @ObservationIgnored private var lastWrite: Task<Void, Never>?
    @ObservationIgnored private var queuedWrites = 0
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var itemsBeforeWrites: [BoardItem] = []
    @ObservationIgnored private var aWriteFailed = false
    @ObservationIgnored private var shouldReload = false

    init(boardID: String, api: APIClient, showMessage: @escaping (String) -> Void) {
        self.boardID = boardID
        self.api = api
        self.showMessage = showMessage
    }

    var newestFirst: [BoardItem] {
        items
            .filter { $0.content != .unsupported }
            .sorted { ($0.addedAt, $0.zIndex) > ($1.addedAt, $1.zIndex) }
    }

    func item(_ id: String) -> BoardItem? {
        items.first { $0.id == id }
    }

    func load() async {
        if phase != .loaded {
            phase = .loading
        }
        do {
            var fetched: [BoardItem]
            var fetchedRevision: Int
            repeat {
                fetchedRevision = revision
                fetched = try await api.items(boardID: boardID)
            } while fetchedRevision != revision
            if queuedWrites == 0 {
                items = fetched
            } else {
                shouldReload = true
            }
            phase = .loaded
        } catch {
            if isCancellation(error) { return }
            if phase == .loaded {
                showMessage(userMessage(for: error))
            } else {
                phase = .failed(userMessage(for: error))
            }
        }
    }

    // MARK: Adding

    func addProduct(url: String) async {
        let pending = PendingAdd(url: url)
        pendingAdds.insert(pending, at: 0)
        defer { pendingAdds.removeAll { $0.id == pending.id } }
        do {
            let parsed = try await api.parse(url: url)
            try await enqueue {
                let product = NewProduct(url: url, parsed: parsed, at: Self.openPosition(below: self.items))
                self.items.append(try await self.api.addProduct(boardID: self.boardID, product))
            }
        } catch {
            showMessage(userMessage(for: error))
        }
    }

    func addText(_ content: String) async throws {
        try await enqueue {
            let position = Self.openPosition(below: self.items)
            self.items.append(try await self.api.addText(boardID: self.boardID, content: content, at: position))
        }
    }

    static func openPosition(below items: [BoardItem]) -> CGPoint {
        guard let left = items.map(\.x).min(), let bottom = items.map({ $0.y + $0.height }).max() else {
            return CGPoint(x: 80, y: 80)
        }
        return CGPoint(x: left, y: bottom + 24)
    }

    // MARK: Editing

    func patchProduct(_ id: String, _ patch: ProductPatch) async throws -> BoardItem {
        try await enqueue {
            let updated = try await self.api.patchProduct(id: id, patch)
            self.update(id) { $0 = updated }
            return updated
        }
    }

    func updateText(_ id: String, content: String) async throws {
        try await enqueue {
            try await self.api.patchText(id: id, content: content)
            self.update(id) { item in
                guard var text = item.text else { return }
                text.textContent = content
                item.content = .text(text)
            }
        }
    }

    func refresh(_ id: String) async {
        guard refreshingIDs.insert(id).inserted else { return }
        defer { refreshingIDs.remove(id) }
        do {
            try await api.reparse(id: id)
            await load()
            showMessage("Refreshed from the product page.")
        } catch let error as APIError where error.code == "INTERNAL_SERVER_ERROR" {
            showMessage("Couldn’t read the product page. Try again later.")
        } catch {
            showMessage(userMessage(for: error))
        }
    }

    func rotate(_ id: String, imageID: String) async {
        guard let image = item(id)?.product?.images.first(where: { $0.id == imageID }) else { return }
        let rotation = (image.rotation + 90) % 360
        await optimistically {
            self.updateImages(id) { images in
                for index in images.indices where images[index].id == imageID {
                    images[index].rotation = rotation
                }
            }
        } request: {
            try await self.api.setRotation(id: id, imageID: imageID, rotation: rotation)
        }
    }

    func setCover(_ id: String, imageID: String) async {
        await optimistically {
            self.updateImages(id) { images in
                guard let index = images.firstIndex(where: { $0.id == imageID }) else { return }
                images.insert(images.remove(at: index), at: 0)
            }
        } request: {
            try await self.api.setCover(id: id, imageID: imageID)
        }
    }

    // MARK: Tags

    func tagNames() async -> [String] {
        (try? await api.tags(boardID: boardID).map(\.name)) ?? []
    }

    func addTag(_ raw: String, to id: String) async {
        let name = Self.normalizeTag(raw)
        guard !name.isEmpty, let item = item(id), !item.tags.contains(name) else { return }
        guard name.count <= 64 else {
            showMessage("Tags can be up to 64 characters.")
            return
        }
        await optimistically {
            self.update(id) { $0.tags = ($0.tags + [name]).sorted() }
        } request: {
            try await self.api.addTag(name, itemID: id)
        }
    }

    func removeTag(_ name: String, from id: String) async {
        await optimistically {
            self.update(id) { $0.tags.removeAll { $0 == name } }
        } request: {
            try await self.api.removeTag(name, itemID: id)
        }
    }

    static func normalizeTag(_ raw: String) -> String {
        raw.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    // MARK: Trash

    func moveToTrash(_ id: String) async {
        await optimistically {
            self.items.removeAll { $0.id == id }
        } request: {
            try await self.api.trashItem(id: id)
        }
    }

    func trashedItems() async throws -> [BoardItem] {
        try await api.trash(boardID: boardID)
    }

    func restore(_ item: BoardItem) async throws {
        try await enqueue {
            try await self.api.restoreItem(id: item.id)
            self.items.append(item)
        }
    }

    func purge(_ item: BoardItem) async throws {
        try await api.purgeItem(id: item.id)
    }

    func emptyTrash() async throws {
        try await api.emptyTrash(boardID: boardID)
    }

    // MARK: Writes

    private func optimistically(
        _ change: () -> Void,
        request: @escaping () async throws -> Void
    ) async {
        let before = items
        change()
        do {
            try await enqueue(before: before, request)
        } catch {
            showMessage(userMessage(for: error))
        }
    }

    // Writes run one at a time so rapid edits to the same item reach the server in order.
    private func enqueue<Output: Sendable>(
        before: [BoardItem]? = nil,
        _ operation: @escaping () async throws -> Output
    ) async throws -> Output {
        if queuedWrites == 0 {
            itemsBeforeWrites = before ?? items
        }
        queuedWrites += 1
        revision += 1
        let previous = lastWrite
        let task = Task {
            await previous?.value
            do {
                let output = try await operation()
                finishWrite(failed: false)
                return output
            } catch {
                finishWrite(failed: true)
                throw error
            }
        }
        lastWrite = Task { _ = await task.result }
        return try await task.value
    }

    private func finishWrite(failed: Bool) {
        queuedWrites -= 1
        revision += 1
        aWriteFailed = aWriteFailed || failed
        guard queuedWrites == 0, aWriteFailed || shouldReload else { return }
        if aWriteFailed {
            items = itemsBeforeWrites
        }
        aWriteFailed = false
        shouldReload = false
        Task { await load() }
    }

    private func update(_ id: String, _ change: (inout BoardItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
    }

    private func updateImages(_ id: String, _ change: (inout [BoardImage]) -> Void) {
        update(id) { item in
            guard var product = item.product else { return }
            change(&product.images)
            item.content = .product(product)
        }
    }
}
