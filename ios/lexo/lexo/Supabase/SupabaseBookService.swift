//
//  SupabaseBookService.swift
//  lexo
//
//  Created by Tyler Garriott on 3/18/26.
//

import Foundation
import Supabase

final class SupabaseBookService {
    private let client = SupabaseManager.shared.client

    struct BookInsert: Encodable {
        let title: String
        let author: String?
        let primary_cover_url: String?
        let published_date: String?
        let isbn10: [String]?
        let isbn13: [String]?
        let work_key: String?
        let review_count: Int
        let average_rating: Double?
        let cover_urls: [String]?
        let publisher: String?
        let number_of_pages: Int?
        let first_publish_year: Int?
    }

    func fetchBookByID(_ id: UUID) async throws -> DatabaseBook? {
        let books: [DatabaseBook] = try await client
            .from("books")
            .select(
                """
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
                """
            )
            .eq("id", value: id)
            .limit(1)
            .execute()
            .value

        return books.first
    }

    func findBookByWorkKey(_ workKey: String) async throws -> DatabaseBook? {
        print("[SupabaseBookService] Looking up existing book by work_key: \(workKey)")

        let books: [DatabaseBook] = try await client
            .from("books")
            .select(
                """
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
                """
            )
            .eq("work_key", value: workKey)
            .limit(1)
            .execute()
            .value

        if let first = books.first {
            print("[SupabaseBookService] Found existing book: \(first.title)")
            return first
        }

        print("[SupabaseBookService] No existing book found for work_key: \(workKey)")
        return nil
    }

    func insertBook(from openLibraryBook: OpenLibraryBook) async throws -> DatabaseBook {
        let allISBNs = openLibraryBook.isbn ?? []
        let isbn10 = allISBNs.filter { $0.count == 10 }
        let isbn13 = allISBNs.filter { $0.count == 13 }

        let smallCoverURL = openLibraryBook.coverURL(size: .small)?.absoluteString
        let mediumCoverURL = openLibraryBook.coverURL(size: .medium)?.absoluteString
        let largeCoverURL = openLibraryBook.coverURL(size: .large)?.absoluteString
        let coverURLs = [smallCoverURL, mediumCoverURL, largeCoverURL].compactMap { $0 }

        let payload = BookInsert(
            title: openLibraryBook.title,
            author: openLibraryBook.author,
            primary_cover_url: largeCoverURL,
            published_date: nil,
            isbn10: isbn10.isEmpty ? nil : isbn10,
            isbn13: isbn13.isEmpty ? nil : isbn13,
            work_key: openLibraryBook.key,
            review_count: 0,
            average_rating: openLibraryBook.ratingsAverage,
            cover_urls: coverURLs.isEmpty ? nil : coverURLs,
            publisher: openLibraryBook.publisher?.first,
            number_of_pages: openLibraryBook.numberOfPagesMedian,
            first_publish_year: openLibraryBook.firstPublishYear
        )

        print("[SupabaseBookService] Inserting new book with payload:")
        print("[SupabaseBookService] title = \(payload.title)")
        print("[SupabaseBookService] author = \(payload.author ?? "nil")")
        print("[SupabaseBookService] primary_cover_url = \(payload.primary_cover_url ?? "nil")")
        print("[SupabaseBookService] published_date = \(payload.published_date ?? "nil")")
        print("[SupabaseBookService] isbn10 = \(payload.isbn10 ?? [])")
        print("[SupabaseBookService] isbn13 = \(payload.isbn13 ?? [])")
        print("[SupabaseBookService] work_key = \(payload.work_key ?? "nil")")
        print("[SupabaseBookService] review_count = \(payload.review_count)")
        print("[SupabaseBookService] average_rating = \(payload.average_rating.map { String($0) } ?? "nil")")
        print("[SupabaseBookService] cover_urls = \(payload.cover_urls ?? [])")
        print("[SupabaseBookService] publisher = \(payload.publisher ?? "nil")")
        print("[SupabaseBookService] number_of_pages = \(payload.number_of_pages.map { String($0) } ?? "nil")")
        print("[SupabaseBookService] first_publish_year = \(payload.first_publish_year.map { String($0) } ?? "nil")")

        let inserted: [DatabaseBook] = try await client
            .from("books")
            .insert(payload)
            .select(
                """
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
                """
            )
            .execute()
            .value

        guard let book = inserted.first else {
            throw NSError(
                domain: "SupabaseBookService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to insert book into Supabase"]
            )
        }

        print("[SupabaseBookService] Insert succeeded for book: \(book.title)")
        return book
    }

    func materializeBookIfNeeded(from openLibraryBook: OpenLibraryBook) async throws -> DatabaseBook {
        print("[SupabaseBookService] materializeBookIfNeeded called for title: \(openLibraryBook.title)")

        if let existing = try await findBookByWorkKey(openLibraryBook.key) {
            print("[SupabaseBookService] Returning existing database record")
            return existing
        }

        print("[SupabaseBookService] No existing record found, inserting new one")
        return try await insertBook(from: openLibraryBook)
    }
}
