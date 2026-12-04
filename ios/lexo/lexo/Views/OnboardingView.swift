//
//  OnboardingView.swift
//  lexo
//

import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var currentPage = 0
    @State private var hasSignedUp = false

    var body: some View {
        ZStack {
            Color.backgroundPrimary
                .ignoresSafeArea()

            TabView(selection: $currentPage) {
                // MARK: - Feature Pages
                featurePage(
                    icon: "book.fill",
                    title: "Track Your Reading",
                    subtitle: "Keep a personal library of everything you've read, are reading, and want to read."
                )
                .tag(0)

                featurePage(
                    icon: "chart.bar.fill",
                    title: "Reading Sessions",
                    subtitle: "Time your reading sessions and watch your progress grow over time."
                )
                .tag(1)

                featurePage(
                    icon: "person.2.fill",
                    title: "Connect with Readers",
                    subtitle: "Follow friends, share updates, and discover new books through your community."
                )
                .tag(2)

                // MARK: - Sign Up Page
                signUpPage
                    .tag(3)

                // MARK: - Post-Signup Skeleton Pages
                if hasSignedUp {
                    goalPage
                        .tag(4)

                    readingPreferencesPage
                        .tag(5)

                    finalPage
                        .tag(6)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .animation(.easeInOut, value: currentPage)
        }
    }

    // MARK: - Feature Page Template

    private func featurePage(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: icon)
                .font(.system(size: 64))
                .foregroundStyle(.accent)

            Text(title)
                .font(.custom("AveriaSerifLibre-Bold", size: 28))
                .multilineTextAlignment(.center)

            Text(subtitle)
                .font(.system(size: 16, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Spacer()

            Button {
                withAnimation { currentPage += 1 }
            } label: {
                Text("Next")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.accent)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 60)
        }
    }

    // MARK: - Sign Up Page

    private var signUpPage: some View {
        OnboardingSignUpPage(
            onSignedUp: {
                hasSignedUp = true
                withAnimation { currentPage = 4 }
            }
        )
        .environmentObject(authViewModel)
    }

    // MARK: - Goal Page (Skeleton)

    private var goalPage: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "target")
                .font(.system(size: 64))
                .foregroundStyle(.accent)

            Text("Set a Reading Goal")
                .font(.custom("AveriaSerifLibre-Bold", size: 28))
                .multilineTextAlignment(.center)

            Text("How many books do you want to read this year?")
                .font(.system(size: 16, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            // Skeleton goal picker
            HStack(spacing: 24) {
                ForEach([12, 24, 52], id: \.self) { count in
                    goalOption(count: count)
                }
            }
            .padding(.top, 12)

            Spacer()

            Button {
                withAnimation { currentPage = 5 }
            } label: {
                Text("Next")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.accent)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(.horizontal, 24)

            Button {
                withAnimation { currentPage = 5 }
            } label: {
                Text("Skip")
                    .font(.system(size: 15, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 60)
        }
    }

    @State private var selectedGoal: Int? = nil

    private func goalOption(count: Int) -> some View {
        Button {
            selectedGoal = count
        } label: {
            VStack(spacing: 6) {
                Text("\(count)")
                    .font(.custom("AveriaSerifLibre-Bold", size: 28))
                Text("books")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 80, height: 80)
            .background(selectedGoal == count ? Color.accent.opacity(0.15) : Color(.secondarySystemFill))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(selectedGoal == count ? Color.accent : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Reading Preferences Page (Skeleton)

    private var readingPreferencesPage: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "books.vertical.fill")
                .font(.system(size: 64))
                .foregroundStyle(.accent)

            Text("What Do You Like to Read?")
                .font(.custom("AveriaSerifLibre-Bold", size: 28))
                .multilineTextAlignment(.center)

            Text("Pick some genres to help us personalize your experience.")
                .font(.system(size: 16, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            // Skeleton genre chips
            genreChips
                .padding(.top, 8)

            Spacer()

            Button {
                withAnimation { currentPage = 6 }
            } label: {
                Text("Next")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.accent)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(.horizontal, 24)

            Button {
                withAnimation { currentPage = 6 }
            } label: {
                Text("Skip")
                    .font(.system(size: 15, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 60)
        }
    }

    @State private var selectedGenres: Set<String> = []

    private let genres = [
        "Fiction", "Non-Fiction", "Sci-Fi", "Fantasy",
        "Mystery", "Romance", "Biography", "History",
        "Self-Help", "Horror", "Poetry", "Classics"
    ]

    private var genreChips: some View {
        LazyVGrid(columns: [
            GridItem(.adaptive(minimum: 90), spacing: 10)
        ], spacing: 10) {
            ForEach(genres, id: \.self) { genre in
                Button {
                    if selectedGenres.contains(genre) {
                        selectedGenres.remove(genre)
                    } else {
                        selectedGenres.insert(genre)
                    }
                } label: {
                    Text(genre)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(selectedGenres.contains(genre) ? Color.accent.opacity(0.15) : Color(.secondarySystemFill))
                        .foregroundStyle(selectedGenres.contains(genre) ? Color.accent : .primary)
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(selectedGenres.contains(genre) ? Color.accent : Color.clear, lineWidth: 1.5)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24)
    }

    // MARK: - Final Page

    private var finalPage: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)

            Text("You're All Set!")
                .font(.custom("AveriaSerifLibre-Bold", size: 28))
                .multilineTextAlignment(.center)

            Text("Start exploring your library and connect with other readers.")
                .font(.system(size: 16, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Spacer()

            // This doesn't need to do anything special —
            // the user is already signed up, so RootView will
            // transition to the main app.
            Button {
                // No-op: RootView handles the transition since the user is already authenticated
            } label: {
                Text("Get Started")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.accent)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 60)
        }
    }
}

// MARK: - Sign Up Subview

private struct OnboardingSignUpPage: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    var onSignedUp: () -> Void

    @State private var email = ""
    @State private var password = ""
    @State private var username = ""
    @State private var isSignIn = false

    @FocusState private var focusedField: Field?

    enum Field: Hashable {
        case email, password, username
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer()
                    .frame(height: 40)

                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 54))
                    .foregroundStyle(.accent)

                Text(isSignIn ? "Welcome Back" : "Create Your Account")
                    .font(.custom("AveriaSerifLibre-Bold", size: 28))
                    .padding(.top, 16)

                Text(isSignIn ? "Sign in to continue" : "Join the Lexo community")
                    .font(.system(size: 16, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)

                // Form
                VStack(spacing: 14) {
                    if !isSignIn {
                        fieldRow(icon: "at", placeholder: "Username", text: $username, field: .username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    fieldRow(icon: "envelope", placeholder: "Email", text: $email, field: .email)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                        .autocorrectionDisabled()

                    secureFieldRow(icon: "lock", placeholder: "Password", text: $password, field: .password)
                }
                .padding(.top, 28)
                .padding(.horizontal, 24)

                if let error = authViewModel.errorMessage {
                    Text(error)
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                }

                Button {
                    focusedField = nil
                    Task {
                        if isSignIn {
                            await authViewModel.signIn(email: email, password: password)
                        } else {
                            await authViewModel.signUp(email: email, password: password, username: username)
                        }
                        if authViewModel.user != nil {
                            onSignedUp()
                        }
                    }
                } label: {
                    Group {
                        if authViewModel.isLoading {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Text(isSignIn ? "Sign In" : "Create Account")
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
                .padding(.horizontal, 24)
                .padding(.top, 24)

                HStack(spacing: 4) {
                    Text(isSignIn ? "Don't have an account?" : "Already have an account?")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundStyle(.secondary)

                    Button {
                        withAnimation {
                            isSignIn.toggle()
                            authViewModel.errorMessage = nil
                        }
                    } label: {
                        Text(isSignIn ? "Sign Up" : "Sign In")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(.accent)
                    }
                }
                .padding(.top, 16)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .animation(.easeInOut(duration: 0.3), value: isSignIn)
    }

    private func fieldRow(icon: String, placeholder: String, text: Binding<String>, field: Field) -> some View {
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

    private func secureFieldRow(icon: String, placeholder: String, text: Binding<String>, field: Field) -> some View {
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

    private var isFormValid: Bool {
        let hasEmail = !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasPassword = !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if isSignIn {
            return hasEmail && hasPassword
        }
        let hasUsername = !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasEmail && hasPassword && hasUsername
    }
}

#Preview {
    OnboardingView()
        .environmentObject(AuthViewModel())
}
