import ImageIO
import SwiftUI

final class ImageStore {
    static let shared = ImageStore()

    private let cache = NSCache<NSString, UIImage>()
    private let session: URLSession

    private init() {
        cache.totalCostLimit = 150 * 1024 * 1024
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 500 * 1024 * 1024)
        session = URLSession(configuration: configuration)
    }

    func cached(_ url: URL, maxPixels: Int) -> UIImage? {
        cache.object(forKey: Self.key(url, maxPixels))
    }

    func load(_ url: URL, maxPixels: Int) async throws -> UIImage {
        if let image = cached(url, maxPixels: maxPixels) {
            return image
        }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let decoded = await Self.downsample(data, maxPixels: maxPixels)
        else { throw URLError(.cannotDecodeContentData) }
        let image = UIImage(cgImage: decoded)
        cache.setObject(image, forKey: Self.key(url, maxPixels), cost: decoded.bytesPerRow * decoded.height)
        return image
    }

    private static func key(_ url: URL, _ maxPixels: Int) -> NSString {
        "\(maxPixels) \(url.absoluteString)" as NSString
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
    var maxPixels = 800

    @Environment(AppModel.self) private var app
    @State private var loaded: (url: URL, image: UIImage)?
    @State private var failedURL: URL?

    private var url: URL? { image.flatMap { app.api.imageURL($0.url) } }

    private var uiImage: UIImage? {
        guard let url else { return nil }
        return loaded?.url == url ? loaded?.image : ImageStore.shared.cached(url, maxPixels: maxPixels)
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let rotation = image?.rotation ?? 0
            let isQuarterTurn = rotation % 180 != 0
            ZStack {
                if let uiImage {
                    Image(uiImage: uiImage)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .frame(
                            width: isQuarterTurn ? size.height : size.width,
                            height: isQuarterTurn ? size.width : size.height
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
            .frame(width: size.width, height: size.height)
        }
        .background(Theme.surfaceMuted)
        .clipped()
        .contentShape(.rect)
        .task(id: url) {
            guard let url else { return }
            do {
                let image = try await ImageStore.shared.load(url, maxPixels: maxPixels)
                withAnimation(.easeOut(duration: 0.2)) { loaded = (url, image) }
            } catch {
                if !isCancellation(error) { failedURL = url }
            }
        }
    }
}
