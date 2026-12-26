import SwiftUI

@main
struct TackApp: App {
    @State private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .tint(Theme.fg)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system

    var body: some View {
        Group {
            switch app.phase {
            case .checking:
                Eyebrow(text: "Tack")
            case .unreachable:
                LoadFailure(message: "Couldn’t reach Tack. Check your connection.") {
                    await app.restoreSession()
                }
            case .signedOut:
                LoginView()
            case .signedIn:
                BoardScreen()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface)
        .modifier(ToastOverlay())
        .onChange(of: appearance, initial: true) { appearance.apply() }
        .task {
            if app.phase == .checking {
                await app.restoreSession()
            }
        }
    }
}

struct LoadFailure: View {
    let message: String
    let retry: () async -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.fgMuted)
                .multilineTextAlignment(.center)
            Button("Try again") { Task { await retry() } }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: 160)
        }
        .padding(32)
    }
}

struct ToastOverlay: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let toast = app.toast {
                    Button {
                        app.toast = nil
                    } label: {
                        Text(toast.message)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.surface)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Theme.fg, in: .rect(cornerRadius: Theme.Radius.lg))
                            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Dismisses this message")
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(4))
                        if !Task.isCancelled {
                            app.toast = nil
                        }
                    }
                }
            }
            .animation(Theme.panelSpring, value: app.toast)
    }
}
