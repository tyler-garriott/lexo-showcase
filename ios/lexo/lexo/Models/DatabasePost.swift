//
//  DatabasePost.swift
//  lexo
//
//  Created by Tyler Garriott on 3/25/26.
//

import Foundation

enum PostType: String, Codable, CaseIterable {
    case progressUpdate = "progress_update"
    case review = "review"
    case startedReading = "started_reading"
    case finishedReading = "finished_reading"
    case listShare = "list_share"

    var label: String {
        switch self {
        case .progressUpdate: return "Reading"
        case .review:         return "Review"
        case .startedReading: return "Started"
        case .finishedReading: return "Finished"
        case .listShare:      return "List"
        }
    }

    var iconName: String {
        switch self {
        case .progressUpdate: return "book"
        case .review:         return "star.bubble"
        case .startedReading: return "play.fill"
        case .finishedReading: return "checkmark.circle.fill"
        case .listShare:      return "list.bullet"
        }
    }
}

struct DatabasePost: Codable, Identifiable {
    let id: UUID
    let userID: UUID
    let type: String
    let createdAt: String?
    let updatedAt: String?
    let likeCount: Int?
    let commentCount: Int?
    let content: String?
    let bookID: UUID?
    let listID: UUID?
    let readingEventID: UUID?
    let rating: Double?

    var postType: PostType? {
        PostType(rawValue: type)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case type
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case likeCount = "like_count"
        case commentCount = "comment_count"
        case content
        case bookID = "book_id"
        case listID = "list_id"
        case readingEventID = "reading_event_id"
        case rating
    }
}
