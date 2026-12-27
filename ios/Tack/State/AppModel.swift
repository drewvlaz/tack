import SwiftUI

@Observable
final class AppModel {
    enum Phase: Equatable {
        case checking
        case unreachable
        case signedOut
        case signedIn(User)
    }

    struct Toast: Identifiable, Equatable {
        let id = UUID()
        let message: String
    }

    private(set) var phase = Phase.checking
    private(set) var boards: BoardList
    var toast: Toast?
    let images: ImageStore
    private let api: APIClient

    init(api: APIClient = APIClient()) {
        self.api = api
        images = ImageStore(api: api)
        boards = BoardList(api: api, showMessage: { _ in })
        resetBoards()
        api.onUnauthorized = { [weak self] in self?.endSession() }
    }

    func restoreSession() async {
        phase = .checking
        do {
            phase = .signedIn(try await api.currentUser())
        } catch let error as APIError where error.code == "unauthenticated" {
            endSession()
        } catch {
            phase = .unreachable
        }
    }

    func authenticate(_ mode: AuthMode, email: String, password: String) async throws {
        phase = .signedIn(try await api.authenticate(mode, email: email, password: password))
    }

    func signOut() async {
        try? await api.logout()
        ShareOutbox().removeAll()
        endSession()
    }

    func show(_ message: String) {
        toast = Toast(message: message)
        AccessibilityNotification.Announcement(message).post()
    }

    private func endSession() {
        api.clearCookies()
        resetBoards()
        phase = .signedOut
    }

    private func resetBoards() {
        boards = BoardList(api: api, showMessage: { [weak self] in self?.show($0) })
    }
}
