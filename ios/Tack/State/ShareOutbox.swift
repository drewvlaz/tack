import Foundation

/// Pages shared from other apps, kept on disk until they are known to be on a board.
struct ShareOutbox {
    struct Entry {
        let page: SharedPage
        let savedAt: Date
    }

    var folder = SharedStorage.folder.appending(path: "Shares")

    @discardableResult
    func save(_ page: SharedPage) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = file(page.id)
        try JSONEncoder().encode(page).write(to: file, options: .atomic)
        return file
    }

    func entries() -> [Entry] {
        let files = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey]
        )
        return (files ?? []).compactMap { file in
            guard let data = try? Data(contentsOf: file),
                  let page = try? JSONDecoder().decode(SharedPage.self, from: data),
                  let savedAt = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            else { return nil }
            return Entry(page: page, savedAt: savedAt)
        }
        .sorted { $0.savedAt < $1.savedAt }
    }

    func remove(_ page: SharedPage) {
        try? FileManager.default.removeItem(at: file(page.id))
    }

    func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func file(_ id: String) -> URL {
        folder.appending(path: "\(id).json")
    }
}
