import Foundation
import Testing
@testable import Tack

private final class BundleToken {}

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle(for: BundleToken.self).url(forResource: name, withExtension: "json"))
    return try Data(contentsOf: url)
}

@MainActor
struct WireTests {
    @Test func decodesBoards() throws {
        let boards: [Board] = try APIClient.decodeProcedure(fixture("boards"), status: 200)
        #expect(boards == [Board(id: "board-1", name: "My Moodboard", role: .owner)])
    }

    @Test func decodesProductAndTextItems() throws {
        let items: [BoardItem] = try APIClient.decodeProcedure(fixture("items"), status: 200)
        #expect(items.count == 4)

        let item = try #require(items.first { $0.id == "bi-1" })
        let product = try #require(item.product)
        #expect(product.title == "Linen Overshirt")
        #expect(product.price == 128)
        #expect(product.images.count == 3)
        #expect(product.details.first == ItemDetail(label: "Material", value: "100% linen"))
        #expect(item.addedAt == Date(timeIntervalSince1970: 1_749_168_000))

        let note = try #require(items.first { $0.id == "bi-text-1" }?.text)
        #expect(note.textContent == "autumn palette")
        #expect(note.textAlign == .left)
    }

    @Test func unknownItemKindsDoNotBreakTheBoard() throws {
        let json = try String(decoding: fixture("items"), as: UTF8.self)
            .replacingOccurrences(of: #""kind": "text""#, with: #""kind": "video""#)
        let items: [BoardItem] = try APIClient.decodeProcedure(Data(json.utf8), status: 200)
        #expect(items.count == 4)
        #expect(items.filter { $0.content == .unsupported }.count == 1)
    }

    @Test func parsedProductKeepsImageReferencesWhenAdded() throws {
        let parsed: ParseResult = try APIClient.decodeProcedure(fixture("parse"), status: 200)
        let product = NewProduct(url: "https://example.com", parsed: parsed, at: CGPoint(x: 1, y: 2))
        let body = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(product)) as? [String: Any]
        )
        let image = try #require((body["images"] as? [[String: Any]])?.first)
        #expect(image["kind"] as? String == "r2")
        #expect(image["key"] as? String == parsed.images[0].key)
        #expect(body["price"] is NSNull)
    }

    @Test func surfacesProcedureErrors() throws {
        let unauthorized = #expect(throws: APIError.self) {
            let _: [Board] = try APIClient.decodeProcedure(fixture("unauthorized"), status: 401)
        }
        #expect(unauthorized?.code == "UNAUTHORIZED")
        #expect(try userMessage(for: #require(unauthorized)) == "Your session ended. Sign in again.")

        let unsafe = #expect(throws: APIError.self) {
            let _: ParseResult = try APIClient.decodeProcedure(fixture("unsafe-url"), status: 400)
        }
        #expect(try userMessage(for: #require(unsafe)) == "That URL isn’t supported.")

        let html = #expect(throws: APIError.self) {
            let _: [Board] = try APIClient.decodeProcedure(Data("<html>".utf8), status: 502)
        }
        #expect(html?.code == "HTTP_502")
    }

    @Test func queryInputSurvivesURLEncoding() throws {
        let url = try #require(URL(string: "https://example.com/trpc/boards.getItems"))
        let request = try APIClient.queryRequest(url, ["boardId": "a+b&c=\"d\" é"])
        let components = try #require(request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) })
        #expect(components.percentEncodedQuery?.contains("+") == false)
        let input = try #require(components.queryItems?.first?.value)
        #expect(try JSONDecoder().decode([String: String].self, from: Data(input.utf8)) == ["boardId": "a+b&c=\"d\" é"])
    }
}
