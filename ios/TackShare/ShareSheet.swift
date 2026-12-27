import SwiftUI

struct ShareSheet: View {
    @Bindable var model: ShareModel

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 24) {
                if let page = model.page {
                    VStack(alignment: .leading, spacing: 4) {
                        Eyebrow(text: URL(string: page.url)?.host() ?? page.url)
                        Text(page.title ?? page.url)
                            .font(.headline)
                            .foregroundStyle(Theme.fg)
                            .lineLimit(3)
                    }
                }
                switch model.phase {
                case .loading:
                    ProgressView().frame(maxWidth: .infinity)
                case .unavailable(let message):
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(Theme.fgMuted)
                case .failed(let message):
                    ErrorText(message: message)
                    Button("Try again") { Task { await model.load() } }
                        .buttonStyle(PrimaryButtonStyle())
                case .ready(let boards):
                    HStack {
                        Text("Board")
                            .foregroundStyle(Theme.fg)
                        Spacer()
                        Picker("Board", selection: $model.boardID) {
                            ForEach(boards) { Text($0.name).tag($0.id) }
                        }
                        .tint(Theme.fgMuted)
                    }
                    .padding(.leading, 12)
                    .frame(minHeight: 44)
                    .background(Theme.surfaceRaised, in: .rect(cornerRadius: Theme.Radius.md))
                    Button("Add to board", action: model.add)
                        .buttonStyle(PrimaryButtonStyle())
                }
                Spacer()
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface)
            .navigationTitle("Add product")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", action: model.close)
                }
            }
        }
        .task { await model.load() }
    }
}
