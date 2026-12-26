import SwiftUI

struct LoginView: View {
    private enum Field { case email, password }

    @Environment(AppModel.self) private var app
    @State private var mode = AuthMode.login
    @State private var email = ""
    @State private var password = ""
    @State private var showsPassword = false
    @State private var isSubmitting = false
    @State private var error: String?
    @FocusState private var focus: Field?

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Eyebrow(text: "Tack")
                    .padding(.bottom, 12)

                Picker("Authentication mode", selection: $mode) {
                    Text("Sign in").tag(AuthMode.login)
                    Text("Sign up").tag(AuthMode.signup)
                }
                .pickerStyle(.segmented)
                .onChange(of: mode) { error = nil }

                LabeledField(label: "Email") {
                    TextField("", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                }

                LabeledField(label: "Password", error: error) {
                    HStack {
                        Group {
                            if showsPassword {
                                TextField("", text: $password)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                            } else {
                                SecureField("", text: $password)
                            }
                        }
                        .accessibilityLabel("Password")
                        .textContentType(mode == .login ? .password : .newPassword)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(submit)

                        Button(
                            showsPassword ? "Hide password" : "Show password",
                            systemImage: showsPassword ? "eye.slash" : "eye"
                        ) {
                            showsPassword.toggle()
                        }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(Theme.fgMuted)
                    }
                }

                Button(action: submit) {
                    if isSubmitting {
                        ProgressView().tint(Theme.surface)
                    } else {
                        Text(mode == .login ? "Sign in" : "Sign up")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canSubmit)

                Text("Signup is invite-only. Ask the admin to add your email.")
                    .font(.caption)
                    .foregroundStyle(Theme.fgMuted)
                    .multilineTextAlignment(.center)
                    .opacity(mode == .signup ? 1 : 0)
                    .accessibilityHidden(mode != .signup)
            }
            .frame(maxWidth: 384)
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
            .containerRelativeFrame(.vertical) { height, _ in height * 0.85 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    private var canSubmit: Bool {
        !isSubmitting && !email.trimmed.isEmpty && !password.isEmpty
    }

    private func submit() {
        guard canSubmit else { return }
        isSubmitting = true
        error = nil
        Task {
            do {
                try await app.authenticate(mode, email: email.trimmed, password: password)
            } catch {
                self.error = userMessage(for: error)
            }
            isSubmitting = false
        }
    }
}
