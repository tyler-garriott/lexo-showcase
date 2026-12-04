//
//  UserList.swift
//  lexo
//
//  Created by Tyler Garriott on 3/16/26.
//

import Foundation

struct UserList: Identifiable, Codable, Hashable {
    let id: UUID
    let userID: UUID?
    var name: String
    let description: String?
    let isPublic: Bool?
    let bookCount: Int?
    let createdAt: Date
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case name
        case description
        case isPublic = "is_public"
        case bookCount = "book_count"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    init(
        id: UUID = UUID(),
        userID: UUID? = nil,
        name: String,
        description: String? = nil,
        isPublic: Bool? = false,
        bookCount: Int? = 0,
        createdAt: Date = .now,
        updatedAt: String? = nil
    ) {
        self.id = id
        self.userID = userID
        self.name = name
        self.description = description
        self.isPublic = isPublic
        self.bookCount = bookCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
