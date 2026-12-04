//
//  LibraryViewModel.swift
//  lexo
//

import Foundation
import SwiftUI

@MainActor
@Observable
final class LibraryViewModel {

    // MARK: - Shelf State

    private(set) var shelfBooks: [SavedBook] = []
    private(set) var isLoading = false
    var errorMessage: String?

    // MARK: - Custom Lists State

    private(set) var customLists: [UserList] = []

    // MARK: - Dependencies

    private let userBookService = SupabaseUserBookService()
    private(set) var userID: UUID?

    var repository: ListRepository {
        guard let userID else { return LocalListRepository.shared }
        return SupabaseListRepository(userID: userID)
    }

    // MARK: - Computed Properties (replace @Query)

    var currentlyReading: [SavedBook] {
        shelfBooks
            .filter { $0.status == .reading }
            .sorted { $0.dateAdded > $1.dateAdded }
    }

    var readlistBooks: [SavedBook] {
        shelfBooks
            .filter { $0.status == .readlist }
            .sorted { $0.dateAdded > $1.dateAdded }
    }

    var readBooks: [SavedBook] {
        shelfBooks
            .filter { $0.status == .read }
            .sorted { $0.dateAdded > $1.dateAdded }
    }

    var dnfBooks: [SavedBook] {
        shelfBooks
            .filter { $0.status == .dnf }
            .sorted { $0.dateAdded > $1.dateAdded }
    }

    // MARK: - Lookup

    func savedBook(for openLibraryKey: String) -> SavedBook? {
        shelfBooks.first { $0.openLibraryKey == openLibraryKey }
    }

    func books(forKeys keys: [String]) -> [SavedBook] {
        shelfBooks.filter { keys.contains($0.openLibraryKey) }
    }

    // MARK: - Load All (called on login / refresh)

    func loadShelf(userID: UUID) async {
        self.userID = userID
        isLoading = true
        errorMessage = nil

        do {
            let remote = try await userBookService.fetchShelfBooks(userID: userID)
            shelfBooks = remote.compactMap { shelfBook -> SavedBook? in
                guard let workKey = shelfBook.books.workKey, !workKey.isEmpty else { return nil }
                return SavedBook(from: shelfBook)
            }
            customLists = try await repository.fetchCustomLists()
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    func refreshCustomLists() async {
        do {
            customLists = try await repository.fetchCustomLists()
        } catch {
            // Silent fail — lists may already be loaded
        }
    }

    // MARK: - Mutations

    /// Add or update a book's shelf status. Uses optimistic update for instant UI.
    func setShelf(_ book: OpenLibraryBook, status: ReadingStatus) async throws {
        guard let userID else { return }

        // Optimistic update
        let previousBooks = shelfBooks
        if let index = shelfBooks.firstIndex(where: { $0.openLibraryKey == book.key }) {
            shelfBooks[index].status = status
        } else {
            let newBook = SavedBook(from: book, status: status)
            shelfBooks.append(newBook)
        }

        do {
            try await userBookService.saveBook(book, status: status, userID: userID)
        } catch {
            // Rollback on failure
            shelfBooks = previousBooks
            throw error
        }
    }

    /// Remove a book from the shelf entirely. Uses optimistic update.
    func removeFromShelf(bookKey: String) async throws {
        guard let userID else { return }

        // Optimistic update
        let previousBooks = shelfBooks
        shelfBooks.removeAll { $0.openLibraryKey == bookKey }

        do {
            try await userBookService.removeBook(bookWorkKey: bookKey, userID: userID)
        } catch {
            // Rollback on failure
            shelfBooks = previousBooks
            throw error
        }
    }

    /// Clear all state on logout.
    func clear() {
        shelfBooks = []
        customLists = []
        userID = nil
        isLoading = false
        errorMessage = nil
    }
}
