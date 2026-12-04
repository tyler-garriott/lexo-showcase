////
////  AuthView.swift
////  lexo
////
////  Created by Tyler Garriott on 3/20/26.
////
//
//import SwiftUI
//
//struct AuthView: View {
//    @EnvironmentObject var authViewModel: AuthViewModel
//
//    @State private var email = ""
//    @State private var password = ""
//
//    var body: some View {
//        VStack(spacing: 16) {
//            Text("Welcome to Lexo")
//                .font(.largeTitle)
//                .bold()
//
//            TextField("Email", text: $email)
//                .textInputAutocapitalization(.never)
//                .keyboardType(.emailAddress)
//                .autocorrectionDisabled()
//                .textFieldStyle(.roundedBorder)
//
//            SecureField("Password", text: $password)
//                .textFieldStyle(.roundedBorder)
//
//            if let errorMessage = authViewModel.errorMessage {
//                Text(errorMessage)
//                    .foregroundStyle(.red)
//                    .font(.footnote)
//                    .multilineTextAlignment(.center)
//            }
//
//            if authViewModel.isLoading {
//                ProgressView()
//            }
//
//            Button("Sign In") {
//                Task {
//                    await authViewModel.signIn(email: email, password: password)
//                }
//            }
//            .buttonStyle(.borderedProminent)
//            .disabled(email.isEmpty || password.isEmpty || authViewModel.isLoading)
//
//            Button("Create Account") {
//                Task {
//                    await authViewModel.signUp(email: email, password: password)
//                }
//            }
//            .buttonStyle(.bordered)
//            .disabled(email.isEmpty || password.isEmpty || authViewModel.isLoading)
//        }
//        .padding()
//    }
//}
//
//#Preview {
//    AuthView()
//        .environmentObject(AuthViewModel())
//}


import SwiftUI

struct AuthView: View {
    @EnvironmentObject var authViewModel: AuthViewModel

    @State private var email = ""
    @State private var password = ""
    @State private var username = ""
    @State private var isSignUp = false

    @FocusState private var focusedField: Field?

    enum Field: Hashable {
        case email, password, username
    }

    var body: some View {
        ZStack {
            Color.backgroundPrimary
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    Spacer()
                        .frame(height: 80)

                    // MARK: - Logo / Brand
                    brandSection

                    // MARK: - Form Fields
                    formSection
                        .padding(.top, 40)

                    // MARK: - Error
                    if let errorMessage = authViewModel.errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                            .padding(.top, 12)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    // MARK: - Primary Action
                    primaryButton
                        .padding(.top, 24)

                    // MARK: - Toggle Sign In / Sign Up
                    toggleSection
                        .padding(.top, 20)

                    Spacer()
                        .frame(height: 60)
                }
                .padding(.horizontal, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .animation(.easeInOut(duration: 0.3), value: isSignUp)
        .animation(.easeInOut(duration: 0.2), value: authViewModel.errorMessage)
    }

    // MARK: - Brand Section

    private var brandSection: some View {
        VStack(spacing: 10) {
            // App icon / logo placeholder — you can swap this
            // for an actual logo image later
            Image(systemName: "book.fill")
                .font(.system(size: 44))
                .foregroundStyle(.accent)

            Text("Lexo")
                .font(.custom("AveriaSerifLibre-Bold", size: 34))

            Text(isSignUp ? "Create your account" : "Welcome back")
                .font(.system(size: 16, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Form Section

    private var formSection: some View {
        VStack(spacing: 14) {
            if isSignUp {
                customTextField(
                    placeholder: "Username",
                    text: $username,
                    icon: "at",
                    field: .username
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            customTextField(
                placeholder: "Email",
                text: $email,
                icon: "envelope",
                field: .email
            )
            .textInputAutocapitalization(.never)
            .keyboardType(.emailAddress)
            .autocorrectionDisabled()

            customSecureField(
                placeholder: "Password",
                text: $password,
                icon: "lock",
                field: .password
            )
        }
    }

    // MARK: - Custom Text Field

    private func customTextField(
        placeholder: String,
        text: Binding<String>,
        icon: String,
        field: Field
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .frame(width: 20)

            TextField(placeholder, text: text)
                .font(.system(size: 16, design: .rounded))
                .focused($focusedField, equals: field)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color(.secondarySystemFill))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Custom Secure Field

    private func customSecureField(
        placeholder: String,
        text: Binding<String>,
        icon: String,
        field: Field
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .frame(width: 20)

            SecureField(placeholder, text: text)
                .font(.system(size: 16, design: .rounded))
                .focused($focusedField, equals: field)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color(.secondarySystemFill))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Primary Button

    private var primaryButton: some View {
        Button {
            focusedField = nil
            Task {
                if isSignUp {
                    await authViewModel.signUp(
                        email: email,
                        password: password,
                        username: username
                    )
                } else {
                    await authViewModel.signIn(
                        email: email,
                        password: password
                    )
                }
            }
        } label: {
            Group {
                if authViewModel.isLoading {
                    ProgressView()
                        .tint(.white)
                } else {
                    Text(isSignUp ? "Create Account" : "Sign In")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(isFormValid ? Color.accent : Color.accent.opacity(0.4))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .disabled(!isFormValid || authViewModel.isLoading)
    }

    // MARK: - Toggle Section

    private var toggleSection: some View {
        HStack(spacing: 4) {
            Text(isSignUp ? "Already have an account?" : "Don't have an account?")
                .font(.system(size: 14, design: .rounded))
                .foregroundStyle(.secondary)

            Button {
                withAnimation {
                    isSignUp.toggle()
                    authViewModel.errorMessage = nil
                }
            } label: {
                Text(isSignUp ? "Sign In" : "Sign Up")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.accent)
            }
        }
    }

    // MARK: - Validation

    private var isFormValid: Bool {
        let hasEmail = !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasPassword = !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasUsername = !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        if isSignUp {
            return hasEmail && hasPassword && hasUsername
        }
        return hasEmail && hasPassword
    }
}

#Preview {
    AuthView()
        .environmentObject(AuthViewModel())
}
