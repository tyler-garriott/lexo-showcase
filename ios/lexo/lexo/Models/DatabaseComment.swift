//
//  DatabaseComment.swift
//  lexo
//
//  Created by Tyler Garriott on 4/6/26.
//

import Foundation

struct DatabaseComment: Codable, Identifiable {
    let id: UUID
    let userID: UUID
    let postID: UUID?
    let listID: UUID?
    let parentID: UUID?
    let content: String
    let createdAt: String?
    let updatedAt: String?
    let likeCount: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case postID = "post_id"
        case listID = "list_id"
        case parentID = "parent_id"
        case content
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case likeCount = "like_count"
    }
}
