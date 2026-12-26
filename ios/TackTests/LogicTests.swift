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

@MainActor
struct CanvasGeometryTests {
    private let screen = CGRect(x: 0, y: 100, width: 400, height: 600)

    @Test func screenAndCanvasPointsRoundTrip() {
        let viewport = Viewport(offset: CGPoint(x: -30, y: 120), zoom: 0.5)
        let rect = viewport.screenRect(CGRect(x: 40, y: -10, width: 100, height: 50))
        #expect(rect == CGRect(x: 50, y: -125, width: 50, height: 25))
        #expect(viewport.canvasPoint(rect.origin) == CGPoint(x: 40, y: -10))
    }

    @Test func showingEverythingFitsAndCentersTheBoard() {
        let frames = [CGRect(x: -400, y: 0, width: 200, height: 300), CGRect(x: 200, y: 500, width: 200, height: 300)]
        let viewport = Viewport.fitting(frames, in: screen)
        let area = viewport.screenRect(frames[0].union(frames[1]))
        #expect(viewport.zoom == 0.5)
        #expect(area.midX == screen.midX && area.midY == screen.midY)
        #expect(Viewport.fitting([], in: screen) == Viewport())
    }

    @Test func resizingKeepsTheOppositeCornerFixed() {
        let frame = CGRect(x: 0, y: 0, width: 220, height: 400)
        #expect(Corner.topLeft.resize(frame, by: CGSize(width: 20, height: 50)) == CGRect(x: 20, y: 50, width: 200, height: 350))
        #expect(Corner.bottomRight.resize(frame, by: CGSize(width: -900, height: 900)) == CGRect(x: 0, y: 0, width: 120, height: 800))
    }
}
