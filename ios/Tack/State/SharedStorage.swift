import Foundation

/// Storage that both the app and the share extension can read.
enum SharedStorage {
    static let groupID = "group.com.drewvlaz.tack"

    static let defaults = UserDefaults(suiteName: groupID)!

    static let activeBoardKey = "activeBoardId"
    static let lastSharedBoardKey = "lastSharedBoardId"

    static let folder: URL = {
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else {
            fatalError("Add the \(groupID) App Group to this target")
        }
        return url
    }()

    static let cookies: HTTPCookieStorage = {
        let shared = HTTPCookieStorage.sharedCookieStorage(forGroupContainerIdentifier: groupID)
        // Keeps people signed in when they update from a version without the extension.
        for cookie in HTTPCookieStorage.shared.cookies ?? [] {
            shared.setCookie(cookie)
            HTTPCookieStorage.shared.deleteCookie(cookie)
        }
        return shared
    }()

    static var sessionConfiguration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = cookies
        return configuration
    }
}
