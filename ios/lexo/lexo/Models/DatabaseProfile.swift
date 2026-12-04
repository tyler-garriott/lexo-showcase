//
//  DatabaseProfile.swift
//  lexo
//
//  Created by Tyler Garriott on 3/20/26.
//

import Foundation

struct DatabaseProfile: Codable, Identifiable {
    let id: UUID
    let username: String
    let displayName: String?
    let avatarURL: String?
    let headerURL: String?
    let isPrivate: Bool
    let premiumUntil: String?
    let followerCount: Int
    let followingCount: Int
    let pointsTotal: Int
    let pointsActive: Int
    let createdAt: String?
    let settings: [String: String]
    let bio: String?

    enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
        case avatarURL = "avatar_url"
        case headerURL = "header_url"
        case isPrivate = "is_private"
        case premiumUntil = "premium_until"
        case followerCount = "follower_count"
        case followingCount = "following_count"
        case pointsTotal = "points_total"
        case pointsActive = "points_active"
        case createdAt = "created_at"
        case settings
        case bio
    }
}
