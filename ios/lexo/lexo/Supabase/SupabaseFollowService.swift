//
//  SupabaseFollowService.swift
//  lexo
//
//  Created by Cheyenne Hooper on 3/31/26.
//
import Foundation
import Supabase

final class SupabaseFollowService {
    private let client = SupabaseManager.shared.client
    //helpers
    private struct FollowInsert: Codable {
        let follower_id: UUID
        let following_id: UUID
    }

    private struct CountUpdate: Encodable {
        let follower_count: Int
    }

    private struct FollowingCountUpdate: Encodable {
        let following_count: Int
    }

    private struct CountRow: Decodable {
        let followerCount: Int
        let followingCount: Int

        enum CodingKeys: String, CodingKey {
            case followerCount = "follower_count"
            case followingCount = "following_count"
        }
    }

    //check following status
    func isFollowing(followerID: UUID, followingID: UUID) async throws -> Bool {
        let rows: [FollowInsert] = try await client
            .from("follows")
            .select("follower_id, following_id")
            .eq("follower_id", value: followerID)
            .eq("following_id", value: followingID)
            .limit(1)
            .execute()
            .value

        return !rows.isEmpty
    }

    //follow
    func follow(followerID: UUID, followingID: UUID) async throws {
        let payload = FollowInsert(
            follower_id: followerID,
            following_id: followingID
        )

        try await client
            .from("follows")
            .insert(payload)
            .execute()

        //update target's follower count
        let targetCounts = try await fetchCounts(for: followingID)
        try await client
            .from("profiles")
            .update(CountUpdate(follower_count: targetCounts.followerCount + 1))
            .eq("id", value: followingID)
            .execute()

        //update own following count
        let myCounts = try await fetchCounts(for: followerID)
        try await client
            .from("profiles")
            .update(FollowingCountUpdate(following_count: myCounts.followingCount + 1))
            .eq("id", value: followerID)
            .execute()
    }

    //unfollow
    func unfollow(followerID: UUID, followingID: UUID) async throws {
        try await client
            .from("follows")
            .delete()
            .eq("follower_id", value: followerID)
            .eq("following_id", value: followingID)
            .execute()

        //update target's follower count
        let targetCounts = try await fetchCounts(for: followingID)
        try await client
            .from("profiles")
            .update(CountUpdate(follower_count: max(0, targetCounts.followerCount - 1)))
            .eq("id", value: followingID)
            .execute()

        //update your own following count
        let myCounts = try await fetchCounts(for: followerID)
        try await client
            .from("profiles")
            .update(FollowingCountUpdate(following_count: max(0, myCounts.followingCount - 1)))
            .eq("id", value: followerID)
            .execute()
    }

    //more helpers

    private func fetchCounts(for userID: UUID) async throws -> CountRow {
        let rows: [CountRow] = try await client
            .from("profiles")
            .select("follower_count, following_count")
            .eq("id", value: userID)
            .limit(1)
            .execute()
            .value

        return rows.first ?? CountRow(followerCount: 0, followingCount: 0)
    }
}
