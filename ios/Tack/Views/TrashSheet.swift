import SwiftUI

struct TrashSheet: View {
    let model: BoardModel

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var items: [BoardItem] = []
    @State private var phase = LoadPhase.loading
    @State private var purging: BoardItem?
    @State private var confirmsEmpty = false
    @State private var isBusy = false

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .loading:
                    ProgressView()
                case .failed(let message):
                    LoadFailure(message: message, retry: load)
                case .loaded where items.isEmpty:
                    Text("Trash is empty.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.fgMuted)
                case .loaded:
                    List(items) { item in
                        row(item).listRowBackground(Theme.surfaceRaised)
                    }
                    .scrollContentBackground(.hidden)
                    .disabled(isBusy)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.surface)
            .navigationTitle("Trash")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
                if !items.isEmpty {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Empty") { confirmsEmpty = true }
                            .tint(Theme.danger)
                            .disabled(isBusy)
                    }
                }
            }
            .alert("Empty trash?", isPresented: $confirmsEmpty) {
                Button("Cancel", role: .cancel) {}
                Button("Empty trash", role: .destructive) {
                    perform { try await model.emptyTrash() } onSuccess: { items = [] }
                }
            } message: {
                Text("Everything in this board’s trash will be permanently deleted.")
            }
            .alert("Delete forever?", isPresented: Binding { purging != nil } set: { if !$0 { purging = nil } }, presenting: purging) { item in
                Button("Cancel", role: .cancel) {}
                Button("Delete forever", role: .destructive) {
                    perform { try await model.purge(item) } onSuccess: { remove(item) }
                }
            } message: { item in
                Text("“\(item.displayTitle)” can’t be restored after this.")
            }
        }
        .task { await load() }
    }

    private func row(_ item: BoardItem) -> some View {
        HStack(spacing: 12) {
            Group {
                if let product = item.product {
                    RemoteImage(image: product.images.first)
                } else {
                    Image(systemName: "textformat")
                        .foregroundStyle(Theme.fgMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.surfaceMuted)
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(.rect(cornerRadius: Theme.Radius.md))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayTitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.fg)
                    .lineLimit(2)
                HStack(spacing: 20) {
                    Button("Restore") {
                        perform { try await model.restore(item) } onSuccess: { remove(item) }
                    }
                    .foregroundStyle(Theme.fg)
                    .accessibilityLabel("Restore \(item.displayTitle)")
                    Button("Delete forever") { purging = item }
                        .foregroundStyle(Theme.danger)
                        .accessibilityLabel("Delete \(item.displayTitle) forever")
                }
                .font(.footnote.weight(.medium))
                .buttonStyle(.borderless)
                .frame(minHeight: 32)
            }
        }
    }

    private func load() async {
        phase = .loading
        do {
            items = try await model.trashedItems().filter { $0.content != .unsupported }
            phase = .loaded
        } catch {
            if !isCancellation(error) { phase = .failed(userMessage(for: error)) }
        }
    }

    private func remove(_ item: BoardItem) {
        items.removeAll { $0.id == item.id }
    }

    private func perform(_ operation: @escaping () async throws -> Void, onSuccess: @escaping () -> Void) {
        isBusy = true
        Task {
            do {
                try await operation()
                onSuccess()
            } catch {
                app.show(userMessage(for: error))
            }
            isBusy = false
        }
    }
}
