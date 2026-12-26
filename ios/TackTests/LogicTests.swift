import Foundation
import Testing
@testable import Tack

private let us = Locale(identifier: "en_US")
private let germany = Locale(identifier: "de_DE")

private func product(price: Double? = 128, title: String? = "Overshirt") -> Product {
    Product(
        title: title, brand: "Studio", description: nil, price: price, currency: "USD",
        overriddenFields: [], details: [], sourceUrl: "https://example.com", images: []
    )
}

@MainActor
struct ProductDraftTests {
    @Test(arguments: [
        ("12.50", 12.5), ("1,234.50", 1234.5), (".5", 0.5), ("12", 12), ("0", 0),
    ])
    func parsesUSPrices(input: String, expected: Double) {
        #expect(ProductDraft.parse(price: input, locale: us) == expected)
    }

    @Test func usesTheLocalesDecimalSeparator() {
        #expect(ProductDraft.parse(price: "12,50", locale: germany) == 12.5)
        #expect(ProductDraft.parse(price: "1.234,50", locale: germany) == 1234.5)
        #expect(ProductDraft(product(price: 12.5), locale: germany).price == "12,5")
    }

    @Test(arguments: ["12,50", "abc", "-5", ".", "1.2.3", "1,23,456"])
    func rejectsInvalidPrices(input: String) {
        #expect(ProductDraft.parse(price: input, locale: us) == nil)
    }

    @Test func patchContainsOnlyEditedFields() {
        let baseline = ProductDraft(product(), locale: us)
        var draft = baseline
        #expect(draft.patch(from: baseline, locale: us) == ProductPatch())

        draft.title = "  "
        draft.price = "99.95"
        #expect(draft.patch(from: baseline, locale: us).changes == [.title: .null, .price: .number(99.95)])
    }

    @Test func clearedFieldsAreSentAsNull() throws {
        let patch = ProductPatch(changes: [.price: .null], reset: [.title])
        let json = String(decoding: try JSONEncoder().encode(patch), as: UTF8.self)
        #expect(json.contains(#""price":null"#))
        #expect(json.contains(#""reset":["title"]"#))
        #expect(!json.contains("brand"))
    }

    @Test func reportsInvalidFields() {
        var draft = ProductDraft(product(), locale: us)
        draft.price = "free"
        draft.currency = "US"
        #expect(Set(draft.errors(locale: us).keys) == [.price, .currency])
    }
}

@MainActor
struct BoardLogicTests {
    @Test func newItemsGoBelowEverythingElse() throws {
        #expect(BoardModel.openPosition(below: []) == CGPoint(x: 80, y: 80))
        let url = try #require(Bundle(for: Marker.self).url(forResource: "items", withExtension: "json"))
        let items: [BoardItem] = try APIClient.decodeProcedure(Data(contentsOf: url), status: 200)
        let position = BoardModel.openPosition(below: items)
        #expect(items.allSatisfy { position.y > $0.y + $0.height })
    }

    @Test func masonryFillsTheShorterColumn() {
        let tiles = (0..<5).map { Tile.placeholder("\($0)", label: "") }
        let columns = masonry(tiles, columnCount: 2)
        #expect(columns[0].tiles.map(\.id) == ["0", "2", "4"])
        #expect(columns[1].tiles.map(\.id) == ["1", "3"])
    }

    @Test func normalizesTagsLikeTheServer() {
        #expect(BoardModel.normalizeTag("  Fall   Coats ") == "fall coats")
    }

    @Test(arguments: [
        ("example.com/shirt", "https://example.com/shirt"),
        (" http://example.com ", "http://example.com"),
    ])
    func acceptsProductLinks(input: String, expected: String) {
        #expect(productURL(from: input) == expected)
    }

    @Test(arguments: ["", "linen shirt", "ftp://example.com", "javascript://x.y", "localhost"])
    func rejectsOtherText(input: String) {
        #expect(productURL(from: input) == nil)
    }
}

private final class Marker {}
