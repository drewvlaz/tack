import Foundation

struct NewProduct: Encodable {
    let sourceUrl: String
    let title: JSONValue
    let brand: JSONValue
    let description: JSONValue
    let price: JSONValue
    let currency: JSONValue
    let details: [ItemDetail]
    let images: [StoredImage]
    let x: Double
    let y: Double

    init(url: String, parsed: ParseResult, at position: CGPoint) {
        sourceUrl = url
        title = JSONValue(parsed.title)
        brand = JSONValue(parsed.brand)
        description = JSONValue(parsed.description)
        price = JSONValue(parsed.price)
        currency = JSONValue(parsed.currency)
        details = parsed.details
        images = parsed.images
        x = position.x
        y = position.y
    }
}

struct ProductPatch: Encodable, Equatable {
    var changes: [OverridableField: JSONValue] = [:]
    var reset: [OverridableField] = []

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        for (field, value) in changes {
            try container.encode(value, forKey: Key(stringValue: field.rawValue))
        }
        if !reset.isEmpty {
            try container.encode(reset, forKey: Key(stringValue: "reset"))
        }
    }
}

struct SharedPage: Codable, Equatable {
    static let maxTitleLength = 300
    static let maxHTMLLength = 4 * 1024 * 1024

    let id: String
    let boardId: String
    let url: String
    let title: String?
    let html: String?

    init(id: String? = nil, boardID: String, url: String, title: String?, html: String?) {
        self.id = id ?? UUID().uuidString.lowercased()
        boardId = boardID
        self.url = url
        self.title = title.map { String(decoding: $0.utf16.prefix(Self.maxTitleLength), as: UTF16.self) }
        self.html = html.flatMap { $0.isEmpty || $0.utf16.count > Self.maxHTMLLength ? nil : $0 }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(boardId, forKey: .boardId)
        try container.encode(url, forKey: .url)
        try container.encode(title, forKey: .title)
        try container.encode(html, forKey: .html)
    }
}

private struct ItemInput<Item: Encodable>: Encodable {
    let boardId: String
    let item: Item
}

private struct PatchInput<Patch: Encodable>: Encodable {
    let id: String
    let patch: Patch
}

private struct TagsInput: Encodable {
    let boardItemIds: [String]
    let names: [String]
}

let pageReadTimeoutSeconds: TimeInterval = 120

extension APIClient {
    func boards() async throws -> [Board] {
        try await query("boards.list")
    }

    func createBoard(name: String) async throws -> Board {
        try await mutate("boards.create", ["name": name])
    }

    func renameBoard(id: String, name: String) async throws -> Board {
        try await mutate("boards.rename", ["id": id, "name": name])
    }

    func deleteBoard(id: String) async throws {
        try await mutate("boards.delete", ["id": id])
    }

    func leaveBoard(id: String) async throws {
        try await mutate("boards.leave", ["boardId": id])
    }

    func items(boardID: String) async throws -> [BoardItem] {
        try await query("boards.getItems", ["boardId": boardID])
    }

    func parse(url: String) async throws -> ParseResult {
        try await mutate("parseUrl", ["url": url], timeoutSeconds: pageReadTimeoutSeconds)
    }

    func addSharedPage(_ page: SharedPage) async throws {
        try await mutate("addFromPage", page, timeoutSeconds: pageReadTimeoutSeconds)
    }

    func sharedPageUploadRequest() -> URLRequest {
        uploadRequest("addFromPage", timeoutSeconds: pageReadTimeoutSeconds)
    }

    func addProduct(boardID: String, _ product: NewProduct) async throws -> BoardItem {
        try await mutate("boards.addItem", ItemInput(boardId: boardID, item: product))
    }

    func addText(boardID: String, content: String, at position: CGPoint) async throws -> BoardItem {
        struct Note: Encodable {
            let content: String
            let x: Double
            let y: Double
        }
        return try await mutate(
            "boards.addTextItem",
            ItemInput(boardId: boardID, item: Note(content: content, x: position.x, y: position.y))
        )
    }

    func place(id: String, frame: CGRect, zIndex: Double) async throws {
        struct Placement: Encodable {
            let x: Double
            let y: Double
            let width: Double
            let height: Double
            let zIndex: Double
        }
        let placement = Placement(
            x: frame.minX, y: frame.minY, width: frame.width, height: frame.height, zIndex: zIndex
        )
        try await mutate("boards.patchItem", PatchInput(id: id, patch: placement))
    }

    func patchText(id: String, fontSize: Double) async throws {
        try await mutate("boards.patchTextItem", PatchInput(id: id, patch: ["fontSize": fontSize]))
    }

    func patchText(id: String, content: String) async throws {
        try await mutate("boards.patchTextItem", PatchInput(id: id, patch: ["content": content]))
    }

    func patchProduct(id: String, _ patch: ProductPatch) async throws -> BoardItem {
        try await mutate("boards.patchProductItem", PatchInput(id: id, patch: patch))
    }

    func reparse(id: String) async throws {
        try await mutate("boards.reparseItem", ["id": id], timeoutSeconds: pageReadTimeoutSeconds)
    }

    func trashItem(id: String) async throws {
        try await mutate("boards.deleteItem", ["id": id])
    }

    func setCover(id: String, imageID: String) async throws {
        try await mutate("boards.setPrimaryImage", ["id": id, "imageId": imageID])
    }

    func setRotation(id: String, imageID: String, rotation: Int) async throws {
        struct Input: Encodable {
            let id: String
            let imageId: String
            let rotation: Int
        }
        try await mutate(
            "boards.setImageRotation",
            Input(id: id, imageId: imageID, rotation: rotation)
        )
    }

    func tags(boardID: String) async throws -> [BoardTag] {
        try await query("boards.listTags", ["boardId": boardID])
    }

    func addTag(_ name: String, itemID: String) async throws {
        try await mutate("boards.addTags", TagsInput(boardItemIds: [itemID], names: [name]))
    }

    func removeTag(_ name: String, itemID: String) async throws {
        try await mutate("boards.removeTags", TagsInput(boardItemIds: [itemID], names: [name]))
    }

    func trash(boardID: String) async throws -> [BoardItem] {
        try await query("boards.listTrash", ["boardId": boardID])
    }

    func restoreItem(id: String) async throws {
        try await mutate("boards.restoreItem", ["id": id])
    }

    func purgeItem(id: String) async throws {
        try await mutate("boards.purgeItem", ["id": id])
    }

    func emptyTrash(boardID: String) async throws {
        try await mutate("boards.emptyTrash", ["boardId": boardID])
    }
}
