import SwiftUI

struct RemoteImage: View {
    private struct Request: Equatable {
        let url: String?
        let attempt: Int
    }

    let image: BoardImage?
    var contentMode = ContentMode.fill
    var size = ImageSize.card
    var offersRetry = false

    @Environment(AppModel.self) private var app
    @State private var loaded: (url: String, image: UIImage)?
    @State private var failedURL: String?
    @State private var attempt = 0

    private var uiImage: UIImage? {
        guard let image else { return nil }
        return loaded?.url == image.url ? loaded?.image : app.images.bestCached(image, upTo: size)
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
                } else if image == nil || failedURL == image?.url {
                    Theme.surfaceMuted
                    if image != nil, offersRetry {
                        VStack(spacing: 12) {
                            Text("Couldn’t load this image.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.fgMuted)
                            Button("Try again") { app.images.retryFailed() }
                                .buttonStyle(.bordered)
                        }
                    } else {
                        Image(systemName: "photo")
                            .font(.title2)
                            .foregroundStyle(Theme.fgSubtle)
                    }
                } else {
                    Pulse()
                }
            }
            .frame(width: bounds.width, height: bounds.height)
        }
        .background(Theme.surfaceMuted)
        .clipped()
        .contentShape(.rect)
        .onChange(of: app.images.retryCount) {
            guard failedURL != nil else { return }
            failedURL = nil
            attempt += 1
        }
        .task(id: Request(url: image?.url, attempt: attempt)) {
            guard let image else { return }
            do {
                let uiImage = try await app.images.load(image, size: size)
                withAnimation(.easeOut(duration: 0.2)) { loaded = (image.url, uiImage) }
            } catch {
                if !isCancellation(error) { failedURL = image.url }
            }
        }
    }
}
