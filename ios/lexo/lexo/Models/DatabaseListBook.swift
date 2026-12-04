//
//  DatabaseListBook.swift
//  lexo
//

import Foundation

/// Represents a row from the `list_books` table in Supabase.
struct DatabaseListBook: Codable, Identifiable {
    let id: UUID?
    let listID: UUID
    let bookID: UUID
    let addedAt: String?
    let notes: String?
    let position: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case listID = "list_id"
        case bookID = "book_id"
        case addedAt = "added_at"
        case notes
        case position
    }
}
