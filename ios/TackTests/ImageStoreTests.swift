import Foundation
import Testing
import UIKit
@testable import Tack

private final class HeldImageServer: URLProtocol {
    nonisolated(unsafe) static var held: [HeldImageServer] = []
    nonisolated(unsafe) static var started = 0
    nonisolated(unsafe) static var cancelled = 0
    private nonisolated(unsafe) var isFinished = false

    override nonisolated init(request: URLRequest, cachedResponse: CachedURLResponse?, client: URLProtocolClient?) {
        super.init(request: request, cachedResponse: cachedResponse, client: client)
    }

    override nonisolated class func canInit(with request: URLRequest) -> Bool { true }
    override nonisolated class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override nonisolated func startLoading() {
        nonisolated(unsafe) let request = self
        DispatchQueue.main.async {
            Self.started += 1
            Self.held.append(request)
        }
    }

    override nonisolated func stopLoading() {
        nonisolated(unsafe) let request = self
        DispatchQueue.main.async {
            if !request.isFinished { Self.cancelled += 1 }
        }
    }

    static func reset() {
        held = []
        started = 0
        cancelled = 0
    }

    static func respond(status: Int = 200, with data: Data) {
        for request in held {
            request.isFinished = true
            let response = HTTPURLResponse(
                url: request.request.url!, statusCode: status, httpVersion: nil, headerFields: nil
            )!
            request.client?.urlProtocol(request, didReceive: response, cacheStoragePolicy: .notAllowed)
            request.client?.urlProtocol(request, didLoad: data)
            request.client?.urlProtocolDidFinishLoading(request)
        }
        held = []
    }
}

@MainActor
@Suite(.serialized)
struct ImageStoreTests {
    private let store: ImageStore
    private let image = BoardImage(id: "img-1", url: "/api/images/a.png", rotation: 0)
    private let png = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).pngData { $0.fill(CGRect(x: 0, y: 0, width: 10, height: 10)) }

    init() {
        HeldImageServer.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [HeldImageServer.self]
        store = ImageStore(api: APIClient(baseURL: URL(string: "https://tack.test")!), configuration: configuration)
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }

    private func startLoad(_ size: ImageSize) -> Task<UIImage, Error> {
        Task { try await store.load(image, size: size) }
    }

    @Test func sizesShareOneDownload() async throws {
        let thumbnail = startLoad(.thumbnail)
        let full = startLoad(.full)
        try await wait { HeldImageServer.started > 0 }
        try await Task.sleep(for: .milliseconds(50))
        HeldImageServer.respond(with: png)
        _ = try await thumbnail.value
        _ = try await full.value
        #expect(HeldImageServer.started == 1)
        #expect(store.bestCached(image, upTo: .full) != nil)
    }

    @Test func downloadContinuesWhileSomeoneIsWaiting() async throws {
        let leaving = startLoad(.thumbnail)
        let staying = startLoad(.full)
        try await wait { HeldImageServer.started == 1 }
        leaving.cancel()
        await #expect(throws: CancellationError.self) { try await leaving.value }
        HeldImageServer.respond(with: png)
        _ = try await staying.value
        #expect(HeldImageServer.cancelled == 0)
    }

    @Test func downloadStopsWhenNobodyIsWaiting() async throws {
        let loads = [startLoad(.thumbnail), startLoad(.full)]
        try await wait { HeldImageServer.started == 1 }
        loads.forEach { $0.cancel() }
        try await wait { HeldImageServer.cancelled == 1 }
    }

    @Test func reopeningRightAfterClosingStillLoads() async throws {
        let closed = startLoad(.full)
        try await wait { HeldImageServer.started == 1 }
        closed.cancel()
        await #expect(throws: CancellationError.self) { try await closed.value }
        let reopened = startLoad(.full)
        try await wait { HeldImageServer.started == 2 && HeldImageServer.cancelled == 1 }
        HeldImageServer.held.removeFirst()
        HeldImageServer.respond(with: png)
        _ = try await reopened.value
    }

    @Test func failedDownloadCanBeTriedAgain() async throws {
        let failing = startLoad(.card)
        try await wait { HeldImageServer.started == 1 }
        HeldImageServer.respond(status: 500, with: Data())
        await #expect(throws: URLError.self) { try await failing.value }
        let retry = startLoad(.card)
        try await wait { HeldImageServer.started == 2 }
        HeldImageServer.respond(with: png)
        _ = try await retry.value
    }
}
