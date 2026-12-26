import SwiftUI

struct BoardsSheet: View {
    private enum NamePrompt: Equatable {
        case create
        case rename(Board)
    }

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var prompt: NamePrompt?
    @State private var name = ""
    @State private var removing: Board?
    @State private var isSigningOut = false
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system

    var body: some View {
        NavigationStack {
            List {
                section("Your boards", app.boards.boards.filter { $0.role == .owner })
                section("Shared with you", app.boards.boards.filter { $0.role != .owner })
                if case .signedIn(let user) = app.phase {
                    Section {
                        Picker("Theme", selection: $appearance) {
                            ForEach(Appearance.allCases, id: \.self) { appearance in
                                Text(appearance.rawValue.capitalized)
                            }
                        }
                        .foregroundStyle(Theme.fg)
                        .tint(Theme.fgMuted)
                        Button(isSigningOut ? "Signing out…" : "Sign out") {
                            isSigningOut = true
                            Task { await app.signOut() }
                        }
                        .disabled(isSigningOut)
                        .foregroundStyle(Theme.fg)
                    } footer: {
                        Text(user.email)
                    }
                    .listRowBackground(Theme.surfaceRaised)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle("Boards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("New board", systemImage: "plus") {
                        name = ""
                        prompt = .create
                    }
                }
            }
            .alert(prompt == .create ? "New board" : "Rename board", isPresented: $prompt.isPresent, presenting: prompt) { prompt in
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Save") { save(prompt) }
            }
            .alert(
                removing?.role == .owner ? "Delete board?" : "Leave board?",
                isPresented: $removing.isPresent,
                presenting: removing
            ) { board in
                Button("Cancel", role: .cancel) {}
                Button(board.role == .owner ? "Delete" : "Leave", role: .destructive) {
                    Task {
                        if board.role == .owner {
                            await app.boards.delete(board)
                        } else {
                            await app.boards.leave(board)
                        }
                    }
                }
            } message: { board in
                Text(
                    board.role == .owner
                        ? "“\(board.name)” and everything on it will be permanently deleted."
                        : "You’ll lose access to “\(board.name)”. The owner can re-invite you later."
                )
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func section(_ title: String, _ boards: [Board]) -> some View {
        if !boards.isEmpty {
            Section {
                ForEach(boards) { board in
                    row(board)
                }
            } header: {
                Eyebrow(text: title)
            }
            .listRowBackground(Theme.surfaceRaised)
        }
    }

    private func row(_ board: Board) -> some View {
        HStack {
            Button {
                app.boards.select(board.id)
                dismiss()
            } label: {
                HStack {
                    Text(board.name)
                        .foregroundStyle(Theme.fg)
                    Spacer()
                    if board.id == app.boards.activeID {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Theme.fg)
                            .accessibilityHidden(true)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .accessibilityAddTraits(board.id == app.boards.activeID ? .isSelected : [])

            Group {
                Menu {
                    if board.role.canManage {
                        Button("Rename", systemImage: "pencil") {
                            name = board.name
                            prompt = .rename(board)
                        }
                        if app.boards.boards.count > 1 {
                            Button("Delete", systemImage: "trash", role: .destructive) { removing = board }
                        }
                    } else {
                        Button("Leave", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            removing = board
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(Theme.fgMuted)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Options for \(board.name)")
            }
        }
        .buttonStyle(.plain)
    }

    private func save(_ prompt: NamePrompt) {
        let name = name.trimmed
        guard !name.isEmpty else { return }
        guard name.utf16.count <= 80 else {
            app.show("Board names can be up to 80 characters.")
            return
        }
        Task {
            switch prompt {
            case .create:
                if await app.boards.create(name: name) { dismiss() }
            case .rename(let board):
                if name != board.name { await app.boards.rename(board, to: name) }
            }
        }
    }
}
