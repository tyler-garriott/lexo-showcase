//
//  AuthViewModel.swift
//  lexo
//
//  Created by Tyler Garriott on 3/20/26.
// Edited by Cheyenne 3/23/26

/// BASIC SUPABASE AUTHENTICATION MODEL
import Foundation
import Supabase
import Combine

@MainActor
final class AuthViewModel: ObservableObject {
    @Published var session: Session?
    @Published var user: User?
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var sessionChecked = false

    private let client = SupabaseManager.shared.client

    init() {
        Task {
            await loadSession()
        }
    }

    func loadSession() async {
        do {
            let currentSession = try await client.auth.session
            session = currentSession
            user = currentSession.user
        } catch {
            session = nil
            user = nil
        }
        sessionChecked = true
    }

    func signUp(email: String, password: String, username: String) async {
        isLoading = true
        errorMessage = nil

        defer {
            isLoading = false
        }

        do {
            let response = try await client.auth.signUp(
                email: email,
                password: password,
                data: ["username": .string(username)]
            )

            session = response.session
            user = response.user
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signIn(email: String, password: String) async {
        isLoading = true
        errorMessage = nil

        defer {
            isLoading = false
        }

        do {
            let signedInSession = try await client.auth.signIn(
                email: email,
                password: password
            )

            session = signedInSession
            user = signedInSession.user
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() async {
        errorMessage = nil

        do {
            try await client.auth.signOut()
            session = nil
            user = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
