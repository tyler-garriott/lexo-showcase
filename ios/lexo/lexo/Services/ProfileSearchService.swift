//
//  ProfileSearchService.swift
//  lexo
//
//  Search service for user profiles with debounce and caching.
//

import Foundation

@MainActor
@Observable
final class ProfileSearchService {

    // MARK: - Observed state

    var results: [DatabaseProfile] = []
    var isLoading = false
    var errorMessage: String?

    // MARK: - Private

    private var cache: [String: CachedResponse] = [:]
    private let cacheTTL: TimeInterval = 300
    private var searchTask: Task<Void, Never>?
    private let debounceDelay: Duration = .milliseconds(400)
    private let profileService = SupabaseProfileService()

    private struct CachedResponse {
        let profiles: [DatabaseProfile]
        let date: Date
    }

    // MARK: - Public API

    func search(query: String) {
        searchTask?.cancel()

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            isLoading = false
            errorMessage = nil
            return
        }

        let cacheKey = trimmed.lowercased()

        if let cached = cache[cacheKey],
           Date().timeIntervalSince(cached.date) < cacheTTL {
            results = cached.profiles
            isLoading = false
            errorMessage = nil
            return
        }

        isLoading = true
        errorMessage = nil

        searchTask = Task {
            try? await Task.sleep(for: debounceDelay)
            guard !Task.isCancelled else { return }

            do {
                let profiles = try await profileService.searchProfiles(query: trimmed)
                guard !Task.isCancelled else { return }

                cache[cacheKey] = CachedResponse(profiles: profiles, date: .now)
                results = profiles
                isLoading = false
            } catch is CancellationError {
                // Silently ignore cancellation.
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }
}
