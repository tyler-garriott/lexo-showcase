//
//  DatabaseShelfBook.swift
//  lexo
//

import Foundation

/// Represents a `shelf_books` row joined with its book details from Supabase.
/// Decoded from a query like: `shelf_books.select("id, ..., books(...)")`.
struct DatabaseShelfBook: Decodable, Identifiable {
    let id: UUID
    let userID: UUID
    let bookID: UUID
    let addedAt: Date?
    let readingStatus: String
    let rating: Int?
    let review: String?
    let books: DatabaseBook
    let numberOfPages: Int?
    let currentPage: Int?
    let startedAt: Date?
    let finishedAt: Date?
    let lastReadAt: Date?
    let readNumber: Int?

    var status: ReadingStatus {
        ReadingStatus.fromDatabase(readingStatus)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(UUID.self, forKey: .id)
        userID = try container.decode(UUID.self, forKey: .userID)
        bookID = try container.decode(UUID.self, forKey: .bookID)
        addedAt = try Self.decodeDateIfPresent(from: container, forKey: .addedAt)
        readingStatus = try container.decode(String.self, forKey: .readingStatus)
        rating = try container.decodeIfPresent(Int.self, forKey: .rating)
        review = try container.decodeIfPresent(String.self, forKey: .review)
        books = try container.decode(DatabaseBook.self, forKey: .books)
        numberOfPages = try container.decodeIfPresent(Int.self, forKey: .numberOfPages)
        currentPage = try container.decodeIfPresent(Int.self, forKey: .currentPage)
        startedAt = try Self.decodeDateIfPresent(from: container, forKey: .startedAt)
        finishedAt = try Self.decodeDateIfPresent(from: container, forKey: .finishedAt)
        lastReadAt = try Self.decodeDateIfPresent(from: container, forKey: .lastReadAt)
        readNumber = try container.decodeIfPresent(Int.self, forKey: .readNumber)
    }

    private static func decodeDateIfPresent(from container: KeyedDecodingContainer<CodingKeys>, forKey key: CodingKeys) throws -> Date? {
        guard let value = try container.decodeIfPresent(String.self, forKey: key) else {
            return nil
        }

        let isoWithFractional = ISO8601DateFormatter()
        isoWithFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoWithFractional.date(from: value) {
            return date
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: value)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case bookID = "book_id"
        case addedAt = "added_at"
        case readingStatus = "reading_status"
        case rating
        case review
        case books
        case numberOfPages = "number_of_pages"
        case currentPage = "current_page"
        case startedAt = "started_at"
        case finishedAt = "finished_at"
        case lastReadAt = "last_read_at"
        case readNumber = "read_number"
    }
}
