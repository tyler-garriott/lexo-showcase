//
//  SupabaseListRepository.swift
//  lexo
//

import Foundation
import Supabase

final class SupabaseListRepository: ListRepository {
    private let client = SupabaseManager.shared.client
    private let bookService = SupabaseBookService()
    private let userID: UUID

    init(userID: UUID) {
        self.userID = userID
    }

    // MARK: - Encodable helpers

    private struct ListInsert: Encodable {
        let user_id: UUID
        let name: String
    }

    /// Join response: list_books row with nested books → work_key only.
    private struct ListBookWithWorkKey: Decodable {
        let books: BookWorkKey

        struct BookWorkKey: Decodable {
            let work_key: String?
        }
    }

    /// Join response: list_books row with full nested book details.
    private struct ListBookWithBook: Decodable {
        let books: DatabaseBook
    }

    // MARK: - Custom lists

    func fetchCustomLists() async throws -> [UserList] {
        let lists: [UserList] = try await client
            .from("lists")
            .select("id, user_id, name, description, is_public, book_count, created_at, updated_at")
            .eq("user_id", value: userID)
            .order("name")
            .execute()
            .value

        return lists
    }

    func createCustomList(name: String) async throws -> UserList {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            throw ListRepositoryError.invalidName
        }

        guard !isReservedSystemListName(trimmed) else {
            throw ListRepositoryError.reservedName
        }

        // Check for duplicate names for this user
        let existing: [UserList] = try await client
            .from("lists")
            .select("id, user_id, name, description, is_public, book_count, created_at, updated_at")
            .eq("user_id", value: userID)
            .ilike("name", pattern: trimmed)
            .limit(1)
            .execute()
            .value

        guard existing.isEmpty else {
            throw ListRepositoryError.duplicateName
        }

        let payload = ListInsert(user_id: userID, name: trimmed)
        let inserted: [UserList] = try await client
            .from("lists")
            .insert(payload)
            .select("id, user_id, name, description, is_public, book_count, created_at, updated_at")
            .execute()
            .value

        guard let list = inserted.first else {
            throw ListRepositoryError.invalidName
        }

        return list
    }

    func renameCustomList(id: UUID, newName: String) async throws {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            throw ListRepositoryError.invalidName
        }

        guard !isReservedSystemListName(trimmed) else {
            throw ListRepositoryError.reservedName
        }

        try await client
            .from("lists")
            .update(["name": trimmed])
            .eq("id", value: id)
            .eq("user_id", value: userID)
            .execute()
    }

    func deleteCustomList(id: UUID) async throws {
        // list_books rows should cascade-delete via FK, but delete explicitly to be safe
        try await client
            .from("list_books")
            .delete()
            .eq("list_id", value: id)
            .execute()

        try await client
            .from("lists")
            .delete()
            .eq("id", value: id)
            .eq("user_id", value: userID)
            .execute()
    }

    // MARK: - Full book fetch for lists

    /// Fetches full book details for all books in a given list by joining list_books → books.
    func fetchBooksInList(_ listID: UUID) async throws -> [DatabaseBook] {
        let rows: [ListBookWithBook] = try await client
            .from("list_books")
            .select("books(id, title, author, primary_cover_url, published_date, created_at, updated_at, isbn10, isbn13, work_key, review_count, average_rating, cover_urls, publisher, number_of_pages, first_publish_year)")
            .eq("list_id", value: listID)
            .execute()
            .value

        return rows.map(\.books)
    }

    // MARK: - Per-book list state

    func fetchBookIDs(in listID: UUID) async throws -> [String] {
        // Join through books to get work_key (used as the local book identifier)
        let rows: [ListBookWithWorkKey] = try await client
            .from("list_books")
            .select("books(work_key)")
            .eq("list_id", value: listID)
            .execute()
            .value

        return rows.compactMap { $0.books.work_key }
    }

    func fetchState(for bookID: String) async throws -> ListState {
        // bookID here is the OpenLibrary work key (e.g. "/works/OL123W")
        // Find the database book first
        guard let databaseBook = try await bookService.findBookByWorkKey(bookID) else {
            return ListState(bookID: bookID)
        }

        // Find which of this user's lists contain this book
        // Get all list IDs owned by this user
        let userLists: [UserList] = try await client
            .from("lists")
            .select("id, user_id, name, description, is_public, book_count, created_at, updated_at")
            .eq("user_id", value: userID)
            .execute()
            .value

        let userListIDs = Set(userLists.map(\.id))

        // Get list_books rows for this book
        let listBookRows: [DatabaseListBook] = try await client
            .from("list_books")
            .select("id, list_id, book_id, added_at, notes, position")
            .eq("book_id", value: databaseBook.id)
            .execute()
            .value

        // Filter to only this user's lists
        let matchingIDs = Set(listBookRows.map(\.listID)).intersection(userListIDs)

        return ListState(
            bookID: bookID,
            customListIDs: matchingIDs
        )
    }

    func setCustomListMembership(bookID: String, listID: UUID, isMember: Bool) async throws {
        // Materialize the book in the books table if needed
        // bookID is the OpenLibrary work key — we need to look up or create the DB book.
        // We need the OpenLibraryBook to materialize, but we only have the key.
        // Try to find an existing DB book first.
        guard let databaseBook = try await bookService.findBookByWorkKey(bookID) else {
            print("[SupabaseListRepository] Book not in DB yet for work_key: \(bookID), cannot set list membership")
            return
        }

        if isMember {
            let payload = DatabaseListBook(id: nil, listID: listID, bookID: databaseBook.id, addedAt: nil, notes: nil, position: nil)
            try await client
                .from("list_books")
                .upsert(payload, onConflict: "list_id,book_id")
                .execute()
        } else {
            try await client
                .from("list_books")
                .delete()
                .eq("list_id", value: listID)
                .eq("book_id", value: databaseBook.id)
                .execute()
        }
    }

    private func isReservedSystemListName(_ name: String) -> Bool {
        let reserved = ["reading", "read", "readlist"]
        return reserved.contains(name.lowercased())
    }
}
