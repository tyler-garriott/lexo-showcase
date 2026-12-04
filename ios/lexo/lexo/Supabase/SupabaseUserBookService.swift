//
//  SupabaseUserBookService.swift
//  lexo
//

import Foundation
import Supabase

final class SupabaseUserBookService {
    private let client = SupabaseManager.shared.client
    private let bookService = SupabaseBookService()

    // MARK: - Codable helpers

    private struct ShelfBookUpsert: Encodable {
        let user_id: UUID
        let book_id: UUID
        let reading_status: String
        let number_of_pages: Int?
        let current_page: Int?
        let started_at: String?
        let finished_at: String?
        let last_read_at: String?
        let read_number: Int?
    }

    private func isoString(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    // MARK: - Public API

    /// Fetches all shelf books for a user, joined with book details.
    func fetchShelfBooks(userID: UUID) async throws -> [DatabaseShelfBook] {
        let rows: [DatabaseShelfBook] = try await client
            .from("shelf_books")
            .select("""
                id,
                user_id,
                book_id,
                added_at,
                reading_status,
                rating,
                review,
                number_of_pages,
                current_page,
                started_at,
                finished_at,
                last_read_at,
                read_number,
                books(
                    id,
                    title,
                    author,
                    primary_cover_url,
                    published_date,
                    created_at,
                    updated_at,
                    isbn10,
                    isbn13,
                    work_key,
                    review_count,
                    average_rating,
                    cover_urls,
                    publisher,
                    number_of_pages,
                    first_publish_year
                )
                """)
            .eq("user_id", value: userID)
            .execute()
            .value

        print("[SupabaseUserBookService] Fetched \(rows.count) shelf books for user \(userID)")
        return rows
    }

    /// Ensures the book exists in the `books` table, then upserts a row in
    /// `shelf_books` linking the current user to that book with the given status.
    func saveBook(
        _ openLibraryBook: OpenLibraryBook,
        status: ReadingStatus,
        userID: UUID
    ) async throws {
        let databaseBook = try await bookService.materializeBookIfNeeded(from: openLibraryBook)

        // If the book is being saved directly to the Read shelf (no prior
        // shelf_books row), stamp finished_at + last_read_at so stats and
        // the yearly progress ring can see it. updateStatus handles this
        // for already-shelved books; saveBook has to match that behavior.
        let nowString: String? = {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f.string(from: Date())
        }()

        let finishedAt: String? = (status == .read) ? nowString : nil
        let startedAt: String? = (status == .reading || status == .read) ? nowString : nil
        let lastReadAt: String? = (status == .reading || status == .read) ? nowString : nil

        let payload = ShelfBookUpsert(
            user_id: userID,
            book_id: databaseBook.id,
            reading_status: status.databaseValue,
            number_of_pages: databaseBook.numberOfPages,
            current_page: nil,
            started_at: startedAt,
            finished_at: finishedAt,
            last_read_at: lastReadAt,
            read_number: 1
        )

        try await client
            .from("shelf_books")
            .upsert(payload, onConflict: "user_id,book_id")
            .execute()

        print("[SupabaseUserBookService] Saved \(databaseBook.title) with status \(status.databaseValue) for user \(userID)")
    }

    /// Updates the reading status for an existing shelf_books row.
    func updateStatus(
        _ status: ReadingStatus,
        bookWorkKey: String,
        userID: UUID
    ) async throws {
        guard let databaseBook = try await bookService.findBookByWorkKey(bookWorkKey) else {
            print("[SupabaseUserBookService] No database book found for work_key: \(bookWorkKey), skipping update")
            return
        }

        var updatePayload: [String: AnyJSON] = [
            "reading_status": .string(status.databaseValue)
        ]

        let now = isoString(from: Date())
        if status == .reading {
            updatePayload["started_at"] = .string(now)
            updatePayload["last_read_at"] = .string(now)
            updatePayload["finished_at"] = .null
        } else if status == .read {
            updatePayload["finished_at"] = .string(now)
            updatePayload["last_read_at"] = .string(now)
        }

        try await client
            .from("shelf_books")
            .update(updatePayload)
            .eq("user_id", value: userID)
            .eq("book_id", value: databaseBook.id)
            .execute()

        print("[SupabaseUserBookService] Updated status to \(status.databaseValue) for book \(databaseBook.title)")
    }

    func updateStatus(
        _ status: ReadingStatus,
        bookID: UUID,
        userID: UUID
    ) async throws {
        var updatePayload: [String: AnyJSON] = [
            "reading_status": .string(status.databaseValue)
        ]

        let now = isoString(from: Date())
        if status == .reading {
            updatePayload["started_at"] = .string(now)
            updatePayload["last_read_at"] = .string(now)
            updatePayload["finished_at"] = .null
        } else if status == .read {
            updatePayload["finished_at"] = .string(now)
            updatePayload["last_read_at"] = .string(now)
        }

        try await client
            .from("shelf_books")
            .update(updatePayload)
            .eq("user_id", value: userID)
            .eq("book_id", value: bookID)
            .execute()
    }

    /// Removes the shelf_books row (un-saves the book for this user).
    func removeBook(
        bookWorkKey: String,
        userID: UUID
    ) async throws {
        guard let databaseBook = try await bookService.findBookByWorkKey(bookWorkKey) else {
            print("[SupabaseUserBookService] No database book found for work_key: \(bookWorkKey), skipping removal")
            return
        }

        try await client
            .from("shelf_books")
            .delete()
            .eq("user_id", value: userID)
            .eq("book_id", value: databaseBook.id)
            .execute()

        print("[SupabaseUserBookService] Removed book \(databaseBook.title) for user \(userID)")
    }

    /// Updates the current progress for an existing shelf_books row.
    func updateProgress(
        currentPage: Int,
        bookID: UUID,
        userID: UUID,
        numberOfPages: Int?
    ) async throws {
        let now = isoString(from: Date())
        var updatePayload: [String: AnyJSON] = [
            "current_page": .integer(currentPage),
            "last_read_at": .string(now)
        ]

        let existingRows: [DatabaseShelfBook] = try await client
            .from("shelf_books")
            .select("""
                id,
                user_id,
                book_id,
                added_at,
                reading_status,
                rating,
                review,
                number_of_pages,
                current_page,
                started_at,
                finished_at,
                last_read_at,
                read_number,
                books(
                    id,
                    title,
                    author,
                    primary_cover_url,
                    published_date,
                    created_at,
                    updated_at,
                    isbn10,
                    isbn13,
                    work_key,
                    review_count,
                    average_rating,
                    cover_urls,
                    publisher,
                    number_of_pages,
                    first_publish_year
                )
                """)
            .eq("user_id", value: userID)
            .eq("book_id", value: bookID)
            .limit(1)
            .execute()
            .value

        if let existing = existingRows.first, existing.startedAt == nil {
            updatePayload["started_at"] = AnyJSON.string(now)
        }

        if let numberOfPages, currentPage >= numberOfPages {
            updatePayload["reading_status"] = AnyJSON.string(ReadingStatus.read.databaseValue)
            updatePayload["finished_at"] = AnyJSON.string(now)
        } else {
            updatePayload["reading_status"] = AnyJSON.string(ReadingStatus.reading.databaseValue)
        }

        try await client
            .from("shelf_books")
            .update(updatePayload)
            .eq("user_id", value: userID)
            .eq("book_id", value: bookID)
            .execute()

        print("[SupabaseUserBookService] Updated progress to page \(currentPage) for book \(bookID)")
    }

    /// Starts a new reread cycle for an existing shelf_books row.
    func startReread(
        bookID: UUID,
        userID: UUID
    ) async throws {
        let existingRows: [DatabaseShelfBook] = try await client
            .from("shelf_books")
            .select("""
                id,
                user_id,
                book_id,
                added_at,
                reading_status,
                rating,
                review,
                number_of_pages,
                current_page,
                started_at,
                finished_at,
                last_read_at,
                read_number,
                books(
                    id,
                    title,
                    author,
                    primary_cover_url,
                    published_date,
                    created_at,
                    updated_at,
                    isbn10,
                    isbn13,
                    work_key,
                    review_count,
                    average_rating,
                    cover_urls,
                    publisher,
                    number_of_pages,
                    first_publish_year
                )
                """)
            .eq("user_id", value: userID)
            .eq("book_id", value: bookID)
            .limit(1)
            .execute()
            .value

        guard let existing = existingRows.first else {
            return
        }

        let nextReadNumber = max(existing.readNumber ?? 1, 0) + 1
        let now = isoString(from: Date())

        try await client
            .from("shelf_books")
            .update([
                "reading_status": AnyJSON.string(ReadingStatus.reading.databaseValue),
                "current_page": AnyJSON.integer(0),
                "started_at": AnyJSON.string(now),
                "finished_at": AnyJSON.null,
                "last_read_at": AnyJSON.string(now),
                "read_number": AnyJSON.integer(nextReadNumber)
            ])
            .eq("user_id", value: userID)
            .eq("book_id", value: bookID)
            .execute()

        print("[SupabaseUserBookService] Started reread \(nextReadNumber) for book \(bookID)")
    }
}
