import SwiftUI
import UniformTypeIdentifiers

struct AddLinkSheet: View {
    let model: BoardModel

    @Environment(\.dismiss) private var dismiss
    @State private var link = ""
    @State private var rejectedLink: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                LabeledField(label: "Product link", error: link == rejectedLink ? "Enter a product page link." : nil) {
                    TextField("https://", text: $link)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($isFocused)
                        .onSubmit(submit)
                } accessory: {
                    PasteButton(supportedContentTypes: [.url, .plainText], payloadAction: paste)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                        .tint(Theme.pasteButton)
                }
                Button("Add to board", action: submit)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(link.trimmed.isEmpty)
                Spacer()
            }
            .padding(24)
            .background(Theme.surface)
            .navigationTitle("Add product")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { isFocused = true }
    }

    private func paste(_ providers: [NSItemProvider]) {
        guard let provider = providers.first else { return }
        if provider.canLoadObject(ofClass: URL.self) {
            _ = provider.loadObject(ofClass: URL.self) { @Sendable url, _ in
                Task { @MainActor in link = url?.absoluteString ?? link }
            }
        } else {
            _ = provider.loadObject(ofClass: String.self) { @Sendable text, _ in
                Task { @MainActor in link = text?.trimmed ?? link }
            }
        }
    }

    private func submit() {
        guard let url = productURL(from: link) else {
            rejectedLink = link
            Task { isFocused = true }
            return
        }
        Task { await model.addProduct(url: url) }
        dismiss()
    }
}

struct NoteSheet: View {
    let model: BoardModel
    let note: BoardItem?

    @Environment(\.dismiss) private var dismiss
    @State private var content: String
    @State private var isSaving = false
    @State private var error: String?
    @FocusState private var isFocused: Bool

    init(model: BoardModel, note: BoardItem?) {
        self.model = model
        self.note = note
        _content = State(initialValue: note?.text?.textContent ?? "")
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if let error {
                    ErrorText(message: error)
                }
                TextEditor(text: $content)
                    .focused($isFocused)
                    .accessibilityLabel("Note")
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Theme.surfaceRaised, in: .rect(cornerRadius: Theme.Radius.md))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.Radius.md).strokeBorder(Theme.border)
                    }
            }
            .padding(24)
            .background(Theme.surface)
            .navigationTitle(note == nil ? "Add note" : "Edit note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SheetToolbar(isSaving: isSaving, canSave: !content.trimmed.isEmpty, cancel: { dismiss() }, save: save)
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(isSaving || content != (note?.text?.textContent ?? ""))
        .onAppear { isFocused = true }
    }

    private func save() {
        isSaving = true
        error = nil
        Task {
            do {
                if let note {
                    try await model.updateText(note.id, content: content.trimmed)
                } else {
                    try await model.addText(content.trimmed)
                }
                dismiss()
            } catch {
                self.error = userMessage(for: error)
            }
            isSaving = false
        }
    }
}

struct ProductEditor: View {
    let itemID: String
    let model: BoardModel

    @Environment(\.dismiss) private var dismiss
    @State private var draft: ProductDraft
    @State private var baseline: ProductDraft
    @State private var overridden: [OverridableField]
    @State private var errors: [OverridableField: String] = [:]
    @State private var submitError: String?
    @State private var isSaving = false

    init(itemID: String, product: Product, model: BoardModel) {
        self.itemID = itemID
        self.model = model
        let draft = ProductDraft(product)
        _draft = State(initialValue: draft)
        _baseline = State(initialValue: draft)
        _overridden = State(initialValue: product.overriddenFields)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let submitError {
                        ErrorText(message: submitError)
                    }
                    field(.brand, "Brand") {
                        TextField("", text: $draft.brand)
                    }
                    field(.title, "Title") {
                        TextField("", text: $draft.title, axis: .vertical)
                    }
                    field(.price, "Price") {
                        TextField("", text: $draft.price)
                            .keyboardType(.decimalPad)
                            .monospacedDigit()
                    }
                    field(.currency, "Currency") {
                        TextField("USD", text: $draft.currency)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                    }
                    field(.description, "Description") {
                        TextField("", text: $draft.description, axis: .vertical)
                            .lineLimit(4...)
                    }
                    if overridden.count > 1 {
                        Button("Reset all to product page") { reset(overridden) }
                            .font(.footnote)
                            .foregroundStyle(Theme.fgMuted)
                            .frame(minHeight: 44)
                    }
                }
                .padding(24)
                .disabled(isSaving)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.surface)
            .navigationTitle("Edit product")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SheetToolbar(isSaving: isSaving, canSave: true, cancel: { dismiss() }, save: save)
            }
        }
        .interactiveDismissDisabled(isSaving || draft != baseline)
    }

    private func field(
        _ field: OverridableField,
        _ label: String,
        @ViewBuilder input: () -> some View
    ) -> some View {
        LabeledField(label: label, error: errors[field], field: input) {
            if overridden.contains(field) {
                Button("Reset", systemImage: "arrow.counterclockwise") { reset([field]) }
                    .font(.caption)
                    .foregroundStyle(Theme.fgMuted)
                    .accessibilityLabel("Reset \(label.lowercased()) to the product page’s value")
            }
        }
    }

    private func reset(_ fields: [OverridableField]) {
        submit(ProductPatch(reset: fields)) { updated in
            let fresh = ProductDraft(updated)
            for field in fields {
                draft[field] = fresh[field]
                baseline[field] = fresh[field]
                errors[field] = nil
            }
            overridden = updated.overriddenFields
        }
    }

    private func save() {
        errors = draft.errors()
        guard errors.isEmpty else { return }
        let patch = draft.patch(from: baseline)
        if patch.changes.isEmpty {
            dismiss()
        } else {
            submit(patch) { _ in dismiss() }
        }
    }

    private func submit(_ patch: ProductPatch, onSuccess: @escaping (Product) -> Void) {
        isSaving = true
        submitError = nil
        Task {
            do {
                if let updated = try await model.patchProduct(itemID, patch).product {
                    onSuccess(updated)
                }
            } catch {
                submitError = userMessage(for: error)
            }
            isSaving = false
        }
    }
}

private struct SheetToolbar: ToolbarContent {
    let isSaving: Bool
    let canSave: Bool
    let cancel: () -> Void
    let save: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", systemImage: "xmark", action: cancel)
                .disabled(isSaving)
        }
        ToolbarItem(placement: .confirmationAction) {
            if isSaving {
                ProgressView()
            } else {
                Button("Save", action: save).disabled(!canSave)
            }
        }
    }
}
