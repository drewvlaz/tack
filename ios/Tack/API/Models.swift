import Foundation

struct User: Codable, Equatable {
    let id: String
    let email: String
}

enum BoardRole: String, Codable {
    case owner, editor, viewer

    var canEdit: Bool { self != .viewer }
    var canManage: Bool { self == .owner }
}

struct Board: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    let role: BoardRole
}

struct BoardImage: Decodable, Identifiable, Equatable {
    let id: String
    let url: String
    var rotation: Int
}

struct ItemDetail: Codable, Equatable {
    let label: String
    let value: String
}

enum OverridableField: String, Codable, CaseIterable, CodingKeyRepresentable {
    case title, brand, description, price, currency
}

struct Product: Decodable, Equatable {
    let title: String?
    let brand: String?
    let description: String?
    let price: Double?
    let currency: String
    let overriddenFields: [OverridableField]
    let details: [ItemDetail]
    let sourceUrl: String
    var images: [BoardImage]
}

struct TextNote: Decodable, Equatable {
    enum Alignment: String, Decodable {
        case left, center, right
    }

    var textContent: String
    var textFontSize: Double?
    let textWeight: Double?
    let textColorToken: String?
    let textAlign: Alignment?
}

struct BoardItem: Decodable, Identifiable, Equatable {
    enum Content: Equatable {
        case product(Product)
        case text(TextNote)
        case unsupported
    }

    let id: String
    let addedAt: Date
    let updatedAt: Date
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var zIndex: Double
    var tags: [String]
    var content: Content

    var frame: CGRect {
        get { CGRect(x: x, y: y, width: width, height: height) }
        set {
            x = newValue.minX
            y = newValue.minY
            width = newValue.width
            height = newValue.height
        }
    }

    var product: Product? {
        if case .product(let product) = content { product } else { nil }
    }

    var text: TextNote? {
        if case .text(let text) = content { text } else { nil }
    }

    var displayTitle: String {
        switch content {
        case .product(let product): product.title ?? "Untitled"
        case .text(let text): text.textContent
        case .unsupported: "Untitled"
        }
    }

    private enum CodingKeys: String, CodingKey {
        case id, addedAt, updatedAt, x, y, width, height, zIndex, tags, kind
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        addedAt = try container.decode(Date.self, forKey: .addedAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        x = try container.decode(Double.self, forKey: .x)
        y = try container.decode(Double.self, forKey: .y)
        width = try container.decode(Double.self, forKey: .width)
        height = try container.decode(Double.self, forKey: .height)
        zIndex = try container.decode(Double.self, forKey: .zIndex)
        tags = try container.decode([String].self, forKey: .tags)
        content = switch try container.decode(String.self, forKey: .kind) {
        case "product": .product(try Product(from: decoder))
        case "text": .text(try TextNote(from: decoder))
        default: .unsupported
        }
    }
}

struct BoardTag: Decodable, Equatable {
    let name: String
    let count: Int
}

struct StoredImage: Codable {
    let kind: String
    let key: String?
    let url: String?
    let sourceUrl: String
}

struct ParseResult: Decodable {
    let title: String?
    let brand: String?
    let description: String?
    let price: Double?
    let currency: String?
    let details: [ItemDetail]
    let images: [StoredImage]
    let warnings: [String]
}

enum JSONValue: Encodable, Equatable {
    case string(String)
    case number(Double)
    case null

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    init(_ value: String?) {
        self = value.map(JSONValue.string) ?? .null
    }

    init(_ value: Double?) {
        self = value.map(JSONValue.number) ?? .null
    }
}
