import Foundation
import Testing
@testable import Tack

private final class Marker {}

private final class StubServer: URLProtocol {
    nonisolated(unsafe) static var items = Data()
    nonisolated(unsafe) static var writesSucceed = true
    nonisolated(unsafe) static var failingProcedure: String?
    nonisolated(unsafe) static var readsSucceed = true
    nonisolated(unsafe) static var writes: [String] = []

    override nonisolated init(request: URLRequest, cachedResponse: CachedURLResponse?, client: URLProtocolClient?) {
        super.init(request: request, cachedResponse: cachedResponse, client: client)
    }

    override nonisolated class func canInit(with request: URLRequest) -> Bool { true }
    override nonisolated class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override nonisolated func stopLoading() {}

    override nonisolated func startLoading() {
        let isRead = request.httpMethod == "GET"
        if !isRead { Self.writes.append(request.url!.lastPathComponent) }
        let isFailingProcedure = Self.failingProcedure.map { request.url!.path.hasSuffix($0) } ?? false
        let succeeds = isRead ? Self.readsSucceed : Self.writesSucceed && !isFailingProcedure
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
        StubServer.readsSucceed = true
        StubServer.failingProcedure = nil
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

    @Test func aFailedWriteKeepsOtherWritesThatSucceeded() async throws {
        StubServer.writesSucceed = true
        let model = try await loadedBoard()
        StubServer.failingProcedure = "boards.setImageRotation"
        StubServer.readsSucceed = false
        async let tag: Void = model.addTag("saved", to: "bi-2")
        async let turn: Void = model.rotate("bi-1", imageID: "img-1")
        _ = await (tag, turn)
        #expect(model.item("bi-2")?.tags == ["saved"])
        #expect(rotation(model) == 0)
    }

    @Test func refreshOnlyReportsSuccessAfterReloading() async throws {
        StubServer.writesSucceed = true
        var messages: [String] = []
        let model = try await loadedBoard { messages.append($0) }
        StubServer.readsSucceed = false
        await model.refresh("bi-1")
        #expect(messages == ["Something went wrong."])
    }

    @Test func pollingPicksUpChangesFromOtherDevices() async throws {
        let model = try await loadedBoard()
        let polling = Task { await model.poll(every: .milliseconds(10)) }
        defer { polling.cancel() }
        StubServer.items = Data(#"{"result":{"data":[]}}"#.utf8)
        for _ in 0..<200 where !model.items.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(model.items.isEmpty)
    }

    @Test func pollingFailuresStayQuiet() async throws {
        var messages: [String] = []
        let model = try await loadedBoard { messages.append($0) }
        StubServer.readsSucceed = false
        let polling = Task { await model.poll(every: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(200))
        polling.cancel()
        await polling.value
        #expect(messages.isEmpty)
        #expect(!model.items.isEmpty)
        #expect(model.phase == .loaded)
    }

    @Test func movingACardSavesItOnTopOfTheOthers() async throws {
        StubServer.writesSucceed = true
        let model = try await loadedBoard()
        let frame = CGRect(x: -500, y: 900, width: 220, height: 280)
        let save = model.place("bi-1", in: frame)
        #expect(model.item("bi-1")?.frame == frame)
        await save?.value
        #expect(model.item("bi-1")?.frame == frame)
        #expect(model.item("bi-1")?.zIndex == 2)
    }

    @Test func aMoveThatFailsPutsTheCardBack() async throws {
        StubServer.writesSucceed = false
        let model = try await loadedBoard()
        let original = model.item("bi-1")
        await model.place("bi-1", in: CGRect(x: 0, y: 0, width: 220, height: 280))?.value
        #expect(model.item("bi-1") == original)
    }

    @Test func resizingANoteScalesItsText() async throws {
        StubServer.writesSucceed = true
        let model = try await loadedBoard()
        await model.place("bi-text-1", in: CGRect(x: 420, y: 540, width: 640, height: 160))?.value
        #expect(model.item("bi-text-1")?.text?.textFontSize == 56)
    }

    @Test func failedLinksStayOnTheBoardWithoutOverlapping() async throws {
        StubServer.writesSucceed = false
        let model = try await loadedBoard()
        await model.addProduct(url: "https://a.com", near: CGPoint(x: 2000, y: 2000))
        await model.addProduct(url: "https://b.com", near: CGPoint(x: 2000, y: 2000))
        #expect(model.pendingAdds.map(\.url) == ["https://a.com", "https://b.com"])
        #expect(model.pendingAdds.allSatisfy { $0.error != nil })
        #expect(model.pendingAdds[0].frame != model.pendingAdds[1].frame)
        model.discard(model.pendingAdds[0])
        #expect(model.pendingAdds.map(\.url) == ["https://b.com"])
    }

    // MARK: Shared pages

    private func finishShares(
        ageSeconds: TimeInterval, itemID: String? = nil, writesSucceed: Bool = true
    ) async throws -> (left: Int, messages: [String]) {
        _ = try await loadedBoard()
        StubServer.writesSucceed = writesSucceed
        StubServer.writes = []
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let outbox = ShareOutbox(folder: folder)
        try outbox.save(SharedPage(id: itemID, boardID: "board-1", url: "https://e.com/a", title: "Coat", html: nil))
        var messages: [String] = []
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        let api = APIClient(baseURL: URL(string: "https://tack.test")!, configuration: configuration)
        let boards = BoardList(api: api) { messages.append($0) }
        await boards.finishShares(in: outbox, now: .now.addingTimeInterval(ageSeconds))
        return (outbox.entries().count, messages)
    }

    @Test func sharedPageAlreadyOnTheBoardIsCleared() async throws {
        let result = try await finishShares(ageSeconds: 3600, itemID: "bi-1")
        #expect(result.left == 0)
        #expect(StubServer.writes.isEmpty)
    }

    @Test func recentSharedPageIsLeftToFinishUploading() async throws {
        let result = try await finishShares(ageSeconds: 5)
        #expect(result.left == 1)
        #expect(StubServer.writes.isEmpty)
    }

    @Test func oldSharedPageIsSentAgain() async throws {
        let result = try await finishShares(ageSeconds: 3600)
        #expect(result.left == 0)
        #expect(StubServer.writes == ["addFromPage"])
        #expect(result.messages.isEmpty)
    }

    @Test func rejectedSharedPageIsReported() async throws {
        let result = try await finishShares(ageSeconds: 3600, writesSucceed: false)
        #expect(result.left == 0)
        #expect(result.messages == ["Couldn’t add “Coat”."])
    }

    @Test func oversizedPageIsSentAsALink() {
        let html = String(repeating: "a", count: SharedPage.maxHTMLLength + 1)
        #expect(SharedPage(boardID: "b", url: "https://e.com", title: nil, html: html).html == nil)
    }
}
