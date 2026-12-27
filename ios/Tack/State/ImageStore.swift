import ImageIO
import UIKit

enum ImageSize: Int, CaseIterable {
    case thumbnail = 300
    case card = 800
    case full = 1600

    var downloadPriority: Float {
        switch self {
        case .thumbnail: URLSessionTask.lowPriority
        case .card: URLSessionTask.defaultPriority
        case .full: URLSessionTask.highPriority
        }
    }
}

@Observable
final class ImageStore {
    private struct Download {
        let id: UUID
        let task: URLSessionDataTask
        var waiters: [UUID: CheckedContinuation<Data, Error>] = [:]
    }

    private(set) var retryCount = 0

    private let api: APIClient
    private let session: URLSession
    private let cache = NSCache<NSString, UIImage>()
    @ObservationIgnored private var downloads: [URL: Download] = [:]

    static var defaultConfiguration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 500 * 1024 * 1024)
        return configuration
    }

    init(api: APIClient, configuration: URLSessionConfiguration = defaultConfiguration) {
        self.api = api
        session = URLSession(configuration: configuration)
        cache.totalCostLimit = 150 * 1024 * 1024
    }

    func bestCached(_ image: BoardImage, upTo size: ImageSize) -> UIImage? {
        ImageSize.allCases.reversed()
            .filter { $0.rawValue <= size.rawValue }
            .lazy.compactMap { self.cache.object(forKey: Self.key(image, $0)) }
            .first
    }

    /// Every view whose image failed to load tries again.
    func retryFailed() {
        retryCount += 1
    }

    func prefetch(_ images: [BoardImage], size: ImageSize) async {
        for image in images where !Task.isCancelled {
            _ = try? await load(image, size: size, priority: URLSessionTask.lowPriority)
        }
    }

    func load(_ image: BoardImage, size: ImageSize, priority: Float? = nil) async throws -> UIImage {
        let key = Self.key(image, size)
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let url = api.imageURL(image.url) else { throw URLError(.badURL) }
        let data = try await download(url, priority: priority ?? size.downloadPriority)
        guard let decoded = await Self.downsample(data, maxPixels: size.rawValue) else {
            throw URLError(.cannotDecodeContentData)
        }
        let loaded = UIImage(cgImage: decoded)
        cache.setObject(loaded, forKey: key, cost: decoded.bytesPerRow * decoded.height)
        return loaded
    }

    private static func key(_ image: BoardImage, _ size: ImageSize) -> NSString {
        "\(size.rawValue) \(image.url)" as NSString
    }

    // MARK: Downloads

    /// Callers asking for the same URL share one download, which is cancelled once every caller has been.
    private func download(_ url: URL, priority: Float) async throws -> Data {
        let waiterID = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                var download = downloads[url] ?? startDownload(url, priority: priority)
                download.waiters[waiterID] = continuation
                download.task.priority = max(download.task.priority, priority)
                downloads[url] = download
            }
        } onCancel: {
            Task { @MainActor in stopWaiting(waiterID, for: url) }
        }
    }

    private func startDownload(_ url: URL, priority: Float) -> Download {
        let id = UUID()
        let task = session.dataTask(with: url) { [weak self] data, response, error in
            let result: Result<Data, Error> = if let data, (response as? HTTPURLResponse)?.statusCode == 200 {
                .success(data)
            } else {
                .failure(error ?? URLError(.badServerResponse))
            }
            Task { @MainActor in self?.finish(id, for: url, result) }
        }
        task.priority = priority
        task.resume()
        return Download(id: id, task: task)
    }

    private func finish(_ downloadID: UUID, for url: URL, _ result: Result<Data, Error>) {
        guard downloads[url]?.id == downloadID else { return }
        downloads.removeValue(forKey: url)?.waiters.values.forEach { $0.resume(with: result) }
    }

    private func stopWaiting(_ waiterID: UUID, for url: URL) {
        guard let continuation = downloads[url]?.waiters.removeValue(forKey: waiterID) else { return }
        if let download = downloads[url], download.waiters.isEmpty {
            downloads[url] = nil
            download.task.cancel()
        }
        continuation.resume(throwing: CancellationError())
    }

    // MARK: Decoding

    @concurrent
    private nonisolated static func downsample(_ data: Data, maxPixels: Int) async -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ] as CFDictionary)
    }
}
