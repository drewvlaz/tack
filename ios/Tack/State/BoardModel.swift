import Foundation

struct PendingAdd: Identifiable, Equatable {
    let id = UUID()
    let url: String
    let frame: CGRect
    var error: String?
}

@Observable
final class BoardModel {
    let boardID: String
    private(set) var items: [BoardItem] = []
    private(set) var pendingAdds: [PendingAdd] = []
    private(set) var refreshingIDs: Set<String> = []
    private(set) var phase = LoadPhase.loading

    // The worker gives new items these sizes.
    private static let newProductSize = CGSize(width: 220, height: 400)
    private static let newTextSize = CGSize(width: 240, height: 80)
    private static let cascadeStep: CGFloat = 24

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

    var visibleItems: [BoardItem] {
        items.filter { $0.content != .unsupported }
    }

    func item(_ id: String) -> BoardItem? {
        items.first { $0.id == id }
    }

    @discardableResult
    func load(showsErrors: Bool = true) async -> Bool {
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
                if items != fetched {
                    items = fetched
                }
            } else {
                shouldReload = true
            }
            phase = .loaded
            return true
        } catch {
            if isCancellation(error) { return false }
            if phase != .loaded {
                phase = .failed(userMessage(for: error))
            } else if showsErrors {
                showMessage(userMessage(for: error))
            }
            return false
        }
    }

    /// Picks up changes made on other devices, until the surrounding task is cancelled.
    func poll(every interval: Duration = .seconds(3)) async {
        while (try? await Task.sleep(for: interval)) != nil {
            if phase == .loaded, queuedWrites == 0 {
                await load(showsErrors: false)
            }
        }
    }

    // MARK: Adding

    func addProduct(url: String, near center: CGPoint) async {
        let frame = openFrame(size: Self.newProductSize, near: center)
        let pending = PendingAdd(url: url, frame: frame)
        pendingAdds.append(pending)
        await finishAdding(pending)
    }

    func showFailedAdd(url: String) async {
        if phase != .loaded { await load() }
        let boardArea = items.map(\.frame).reduce(CGRect.null) { $0.union($1) }
        let center = boardArea.isNull ? .zero : CGPoint(x: boardArea.midX, y: boardArea.midY)
        pendingAdds.append(
            PendingAdd(url: url, frame: openFrame(size: Self.newProductSize, near: center), error: "Something went wrong.")
        )
    }

    func retryAdding(_ pending: PendingAdd) async {
        setError(nil, on: pending)
        await finishAdding(pending)
    }

    func discard(_ pending: PendingAdd) {
        pendingAdds.removeAll { $0.id == pending.id }
    }

    func addText(_ content: String, near center: CGPoint) async throws {
        let frame = openFrame(size: Self.newTextSize, near: center)
        _ = try await enqueue {
            try await self.api.addText(boardID: self.boardID, content: content, at: frame.origin)
        } apply: { items, added in
            items.append(added)
        }.value
    }

    private func finishAdding(_ pending: PendingAdd) async {
        let backgroundTime = BackgroundTime()
        defer { backgroundTime.end() }
        do {
            let parsed = try await api.parse(url: pending.url)
            let product = NewProduct(url: pending.url, parsed: parsed, at: pending.frame.origin)
            _ = try await enqueue {
                try await self.api.addProduct(boardID: self.boardID, product)
            } apply: { items, added in
                items.append(added)
            }.value
            discard(pending)
        } catch {
            setError(userMessage(for: error), on: pending)
            showMessage(userMessage(for: error))
        }
    }

    private func setError(_ message: String?, on pending: PendingAdd) {
        guard let index = pendingAdds.firstIndex(where: { $0.id == pending.id }) else { return }
        pendingAdds[index].error = message
    }

    private func openFrame(size: CGSize, near center: CGPoint) -> CGRect {
        let taken = items.map(\.frame.origin) + pendingAdds.map(\.frame.origin)
        var frame = CGRect(
            x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height
        )
        while taken.contains(where: { hypot($0.x - frame.minX, $0.y - frame.minY) < Self.cascadeStep / 2 }) {
            frame = frame.offsetBy(dx: Self.cascadeStep, dy: Self.cascadeStep)
        }
        return frame
    }

    // MARK: Editing

    @discardableResult
    func place(_ id: String, in frame: CGRect) -> Task<Void, Never>? {
        guard let item = item(id) else { return nil }
        let highestOther = items.filter { $0.id != id }.map(\.zIndex).max() ?? 0
        let zIndex = item.zIndex > highestOther ? item.zIndex : highestOther + 1
        let fontSize = item.text.flatMap { text in
            frame.size == item.frame.size ? nil : text.fontSize(resizing: item.frame.size, to: frame.size)
        }
        return optimistically { items in
            items.update(id) { item in
                item.frame = frame
                item.zIndex = zIndex
                guard let fontSize, var text = item.text else { return }
                text.textFontSize = fontSize
                item.content = .text(text)
            }
        } request: {
            try await self.api.place(id: id, frame: frame, zIndex: zIndex)
            if let fontSize {
                try await self.api.patchText(id: id, fontSize: fontSize)
            }
        }
    }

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
        }.value
    }

    func setCover(_ id: String, imageID: String) async {
        await optimistically { items in
            items.updateImages(id) { images in
                guard let index = images.firstIndex(where: { $0.id == imageID }) else { return }
                images.insert(images.remove(at: index), at: 0)
            }
        } request: {
            try await self.api.setCover(id: id, imageID: imageID)
        }.value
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
        }.value
    }

    func removeTag(_ name: String, from id: String) async {
        await optimistically { items in
            items.update(id) { $0.tags.removeAll { $0 == name } }
        } request: {
            try await self.api.removeTag(name, itemID: id)
        }.value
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
        }.value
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
    ) -> Task<Void, Never> {
        let write = enqueue(optimistic: change, request) { items, _ in change(&items) }
        return Task {
            do {
                try await write.value
            } catch {
                showMessage(userMessage(for: error))
            }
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
            let backgroundTime = BackgroundTime()
            defer { backgroundTime.end() }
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
