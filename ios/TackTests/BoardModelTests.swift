import Foundation
import Testing
@testable import Tack

private final class Marker {}

private final class StubServer: URLProtocol {
    nonisolated(unsafe) static var items = Data()
    nonisolated(unsafe) static var writesSucceed = true

    override nonisolated init(request: URLRequest, cachedResponse: CachedURLResponse?, client: URLProtocolClient?) {
        super.init(request: request, cachedResponse: cachedResponse, client: client)
    }

    override nonisolated class func canInit(with request: URLRequest) -> Bool { true }
    override nonisolated class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override nonisolated func stopLoading() {}

    override nonisolated func startLoading() {
        let isRead = request.httpMethod == "GET"
        let succeeds = isRead || Self.writesSucceed
        let response = HTTPURLResponse(
            url: request.url!, statusCode: succeeds ? 200 : 500, httpVersion: nil, headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: isRead ? Self.items : Data(#"{"result":{"data":{"ok":true}}}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
@Suite(.serialized)
struct BoardModelTests {
    private func loadedBoard(onMessage: @escaping (String) -> Void = { _ in }) async throws -> BoardModel {
        let url = try #require(Bundle(for: Marker.self).url(forResource: "items", withExtension: "json"))
        StubServer.items = try Data(contentsOf: url)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        let api = APIClient(baseURL: URL(string: "https://tack.test")!, configuration: configuration)
        let model = BoardModel(boardID: "board-1", api: api, showMessage: onMessage)
        await model.load()
        #expect(model.phase == .loaded)
        return model
    }

    private func rotation(_ model: BoardModel) -> Int? {
        model.item("bi-1")?.product?.images.first { $0.id == "img-1" }?.rotation
    }

    @Test func rapidRotationsAccumulate() async throws {
        StubServer.writesSucceed = true
        let model = try await loadedBoard()
        async let first: Void = model.rotate("bi-1", imageID: "img-1")
        async let second: Void = model.rotate("bi-1", imageID: "img-1")
        _ = await (first, second)
        #expect(rotation(model) == 180)
    }

    @Test func failedWritesRollBackAndTellTheUser() async throws {
        StubServer.writesSucceed = false
        var messages: [String] = []
        let model = try await loadedBoard { messages.append($0) }
        async let first: Void = model.rotate("bi-1", imageID: "img-1")
        async let second: Void = model.moveToTrash("bi-2")
        _ = await (first, second)
        #expect(rotation(model) == 0)
        #expect(model.item("bi-2") != nil)
        #expect(messages.count == 2)
    }
}
