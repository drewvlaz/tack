import ImageIO
import SwiftUI

enum ImageSize: Int, CaseIterable {
    case thumbnail = 200
    case card = 800
    case full = 1600
}

final class ImageStore {
    static let shared = ImageStore()

    private let cache = NSCache<NSString, UIImage>()
    private let session: URLSession
    private var downloads: [URL: Task<Data, Error>] = [:]

    private init() {
        cache.totalCostLimit = 150 * 1024 * 1024
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 500 * 1024 * 1024)
        session = URLSession(configuration: configuration)
    }

    func cached(_ url: URL, size: ImageSize) -> UIImage? {
        cache.object(forKey: Self.key(url, size))
    }

    func bestCached(_ url: URL, upTo size: ImageSize) -> UIImage? {
        ImageSize.allCases.reversed()
            .filter { $0.rawValue <= size.rawValue }
            .lazy.compactMap { self.cached(url, size: $0) }
            .first
    }

    func prefetch(_ urls: [URL], size: ImageSize) async {
        for url in urls where !Task.isCancelled {
            _ = try? await load(url, size: size)
        }
    }

    func load(_ url: URL, size: ImageSize) async throws -> UIImage {
        if let image = cached(url, size: size) {
            return image
        }
        guard let decoded = await Self.downsample(try await download(url), maxPixels: size.rawValue) else {
            throw URLError(.cannotDecodeContentData)
        }
        let image = UIImage(cgImage: decoded)
        cache.setObject(image, forKey: Self.key(url, size), cost: decoded.bytesPerRow * decoded.height)
        return image
    }

    private func download(_ url: URL) async throws -> Data {
        if let download = downloads[url] {
            return try await download.value
        }
        let download = Task {
            defer { downloads[url] = nil }
            let (data, response) = try await session.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            return data
        }
        downloads[url] = download
        return try await download.value
    }

    private static func key(_ url: URL, _ size: ImageSize) -> NSString {
        "\(size.rawValue) \(url.absoluteString)" as NSString
    }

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

struct RemoteImage: View {
    let image: BoardImage?
    var contentMode = ContentMode.fill
    var size = ImageSize.card

    @Environment(AppModel.self) private var app
    @State private var loaded: (url: URL, image: UIImage)?
    @State private var failedURL: URL?

    private var url: URL? { image.flatMap { app.api.imageURL($0.url) } }

    private var uiImage: UIImage? {
        guard let url else { return nil }
        return loaded?.url == url ? loaded?.image : ImageStore.shared.bestCached(url, upTo: size)
    }

    var body: some View {
        GeometryReader { geometry in
            let bounds = geometry.size
            let rotation = image?.rotation ?? 0
            let isQuarterTurn = rotation % 180 != 0
            ZStack {
                if let uiImage {
                    Image(uiImage: uiImage)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .frame(
                            width: isQuarterTurn ? bounds.height : bounds.width,
                            height: isQuarterTurn ? bounds.width : bounds.height
                        )
                        .rotationEffect(.degrees(Double(rotation)))
                        .transition(.opacity)
                } else if url == nil || failedURL == url {
                    Theme.surfaceMuted
                    Image(systemName: "photo")
                        .font(.title2)
                        .foregroundStyle(Theme.fgSubtle)
                } else {
                    Pulse()
                }
            }
            .frame(width: bounds.width, height: bounds.height)
        }
        .background(Theme.surfaceMuted)
        .clipped()
        .contentShape(.rect)
        .task(id: url) {
            guard let url else { return }
            do {
                let image = try await ImageStore.shared.load(url, size: size)
                withAnimation(.easeOut(duration: 0.2)) { loaded = (url, image) }
            } catch {
                if !isCancellation(error) { failedURL = url }
            }
        }
    }
}
