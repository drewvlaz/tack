import Foundation
import UniformTypeIdentifiers

@Observable
final class ShareModel {
    enum Phase: Equatable {
        case loading
        case ready([Board])
        case unavailable(String)
        case failed(String)
    }

    struct Page {
        let url: String
        let title: String?
        let html: String?
    }

    private(set) var phase = Phase.loading
    private(set) var page: Page?
    var boardID = ""

    let close: () -> Void
    private let items: [NSExtensionItem]
    private let api = APIClient()

    init(items: [NSExtensionItem], close: @escaping () -> Void) {
        self.items = items
        self.close = close
    }

    func load() async {
        phase = .loading
        if page == nil {
            page = await readPage()
        }
        guard page != nil else {
            phase = .unavailable("Tack can only add web pages.")
            return
        }
        do {
            let boards = try await api.boards().filter(\.role.canEdit)
            guard let first = boards.first else {
                phase = .unavailable("Open Tack and create a board first.")
                return
            }
            let recent = [SharedStorage.lastSharedBoardKey, SharedStorage.activeBoardKey]
                .compactMap { SharedStorage.defaults.string(forKey: $0) }
            boardID = recent.first { id in boards.contains { $0.id == id } } ?? first.id
            phase = .ready(boards)
        } catch let error as APIError where error.code == "UNAUTHORIZED" {
            phase = .unavailable("Open Tack and sign in first.")
        } catch {
            phase = .failed(userMessage(for: error))
        }
    }

    func add() {
        guard let page else { return }
        do {
            let shared = SharedPage(boardID: boardID, url: page.url, title: page.title, html: page.html)
            let file = try ShareOutbox().save(shared)
            upload(file, id: shared.id)
            SharedStorage.defaults.set(boardID, forKey: SharedStorage.lastSharedBoardKey)
            close()
        } catch {
            phase = .failed("Couldn’t save this page. Try again.")
        }
    }

    private func upload(_ file: URL, id: String) {
        let configuration = URLSessionConfiguration.background(withIdentifier: "share-\(id)")
        configuration.sharedContainerIdentifier = SharedStorage.groupID
        configuration.sessionSendsLaunchEvents = false
        let session = URLSession(configuration: configuration)
        session.uploadTask(with: api.sharedPageUploadRequest(), fromFile: file).resume()
        session.finishTasksAndInvalidate()
    }

    private func readPage() async -> Page? {
        for item in items {
            let title = item.attributedContentText?.string
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) {
                    if let page = await Self.loadRenderedPage(provider) { return page }
                } else if let url = await Self.loadLink(provider) {
                    return Page(url: url, title: title.flatMap { $0.isEmpty ? nil : $0 }, html: nil)
                }
            }
        }
        return nil
    }

    private static func loadRenderedPage(_ provider: NSItemProvider) async -> Page? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.propertyList.identifier) { @Sendable item, _ in
                let results = (item as? NSDictionary)?[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any]
                let url = results?["url"] as? String
                let title = results?["title"] as? String
                let html = results?["html"] as? String
                Task { @MainActor in
                    continuation.resume(
                        returning: url.flatMap(productURL).map { Page(url: $0, title: title, html: html) }
                    )
                }
            }
        }
    }

    private static func loadLink(_ provider: NSItemProvider) async -> String? {
        guard provider.canLoadObject(ofClass: URL.self) else { return nil }
        return await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { @Sendable url, _ in
                Task { @MainActor in
                    continuation.resume(returning: url.flatMap { productURL(from: $0.absoluteString) })
                }
            }
        }
    }
}
