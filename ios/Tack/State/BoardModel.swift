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

    private typealias Change = (inout [BoardItem]) -> Void

    private let api: APIClient
    private let showMessage: (String) -> Void
    @ObservationIgnored private var lastWrite: Task<Void, Never>?
    @ObservationIgnored private var queuedWrites = 0
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var confirmedItems: [BoardItem] = []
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

    @discardableResult
    func load() async -> Bool {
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
            return true
        } catch {
            if isCancellation(error) { return false }
            if phase == .loaded {
                showMessage(userMessage(for: error))
            } else {
                phase = .failed(userMessage(for: error))
            }
            return false
        }
    }

    // MARK: Adding

    func addProduct(url: String) async {
        let pending = PendingAdd(url: url)
        pendingAdds.insert(pending, at: 0)
        defer { pendingAdds.removeAll { $0.id == pending.id } }
        do {
            let parsed = try await api.parse(url: url)
            _ = try await enqueue {
                let product = NewProduct(url: url, parsed: parsed, at: Self.openPosition(below: self.items))
                return try await self.api.addProduct(boardID: self.boardID, product)
            } apply: { items, added in
                items.append(added)
            }.value
        } catch {
            showMessage(userMessage(for: error))
        }
    }

    func addText(_ content: String) async throws {
        _ = try await enqueue {
            let position = Self.openPosition(below: self.items)
            return try await self.api.addText(boardID: self.boardID, content: content, at: position)
        } apply: { items, added in
            items.append(added)
        }.value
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
            try await self.api.patchProduct(id: id, patch)
        } apply: { items, updated in
            items.update(id) { $0 = updated }
        }.value
    }

    func updateText(_ id: String, content: String) async throws {
        try await enqueue {
            try await self.api.patchText(id: id, content: content)
        } apply: { items, _ in
            items.update(id) { item in
                guard var text = item.text else { return }
                text.textContent = content
                item.content = .text(text)
            }
        }.value
    }

    func refresh(_ id: String) async {
        guard refreshingIDs.insert(id).inserted else { return }
        defer { refreshingIDs.remove(id) }
        do {
            try await api.reparse(id: id)
            if await load() {
                showMessage("Refreshed from the product page.")
            }
        } catch let error as APIError where error.code == "INTERNAL_SERVER_ERROR" {
            showMessage("Couldn’t read the product page. Try again later.")
        } catch {
            showMessage(userMessage(for: error))
        }
    }

    func rotate(_ id: String, imageID: String) async {
        guard let image = item(id)?.product?.images.first(where: { $0.id == imageID }) else { return }
        let rotation = (image.rotation + 90) % 360
        await optimistically { items in
            items.updateImages(id) { images in
                for index in images.indices where images[index].id == imageID {
                    images[index].rotation = rotation
                }
            }
        } request: {
            try await self.api.setRotation(id: id, imageID: imageID, rotation: rotation)
        }
    }

    func setCover(_ id: String, imageID: String) async {
        await optimistically { items in
            items.updateImages(id) { images in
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
        await optimistically { items in
            items.update(id) { $0.tags = ($0.tags + [name]).sorted() }
        } request: {
            try await self.api.addTag(name, itemID: id)
        }
    }

    func removeTag(_ name: String, from id: String) async {
        await optimistically { items in
            items.update(id) { $0.tags.removeAll { $0 == name } }
        } request: {
            try await self.api.removeTag(name, itemID: id)
        }
    }

    static func normalizeTag(_ raw: String) -> String {
        raw.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    // MARK: Trash

    func moveToTrash(_ id: String) async {
        await optimistically { items in
            items.removeAll { $0.id == id }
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
        } apply: { items, _ in
            items.append(item)
        }.value
    }

    func purge(_ item: BoardItem) async throws {
        try await api.purgeItem(id: item.id)
    }

    func emptyTrash() async throws {
        try await api.emptyTrash(boardID: boardID)
    }

    // MARK: Writes

    private func optimistically(
        _ change: @escaping Change,
        request: @escaping () async throws -> Void
    ) async {
        do {
            try await enqueue(optimistic: change, request) { items, _ in change(&items) }.value
        } catch {
            showMessage(userMessage(for: error))
        }
    }

    // Writes run one at a time so rapid edits to the same item reach the server in order.
    private func enqueue<Output: Sendable>(
        optimistic: Change? = nil,
        _ request: @escaping () async throws -> Output,
        apply: @escaping (inout [BoardItem], Output) -> Void
    ) -> Task<Output, Error> {
        if queuedWrites == 0 {
            confirmedItems = items
        }
        optimistic?(&items)
        queuedWrites += 1
        revision += 1
        let previous = lastWrite
        let task = Task {
            await previous?.value
            do {
                let output = try await request()
                apply(&confirmedItems, output)
                if optimistic == nil {
                    apply(&items, output)
                }
                finishWrite(failed: false)
                return output
            } catch {
                finishWrite(failed: true)
                throw error
            }
        }
        lastWrite = Task { _ = await task.result }
        return task
    }

    private func finishWrite(failed: Bool) {
        queuedWrites -= 1
        revision += 1
        aWriteFailed = aWriteFailed || failed
        guard queuedWrites == 0, aWriteFailed || shouldReload else { return }
        if aWriteFailed {
            items = confirmedItems
        }
        aWriteFailed = false
        shouldReload = false
        Task { await load() }
    }
}

private extension [BoardItem] {
    mutating func update(_ id: String, _ change: (inout BoardItem) -> Void) {
        guard let index = firstIndex(where: { $0.id == id }) else { return }
        change(&self[index])
    }

    mutating func updateImages(_ id: String, _ change: (inout [BoardImage]) -> Void) {
        update(id) { item in
            guard var product = item.product else { return }
            change(&product.images)
            item.content = .product(product)
        }
    }
}
