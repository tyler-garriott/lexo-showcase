//
//  SupabaseProfileService.swift
//  lexo
// Cheyenne Hooper 3/23/2026
//

import Foundation
import Supabase



struct ProfileUpdate: Encodable {
    let displayName: String?
    let bio: String?
    let avatarURL: String?
    let headerURL: String?

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case bio
        case avatarURL = "avatar_url"
        case headerURL = "header_url"
    }
}

final class SupabaseProfileService {
    private let client = SupabaseManager.shared.client

    func fetchProfile(for userID: UUID) async throws -> DatabaseProfile {
        let profiles: [DatabaseProfile] = try await client
            .from("profiles")
            .select(
                """
                id,
                username,
                display_name,
                avatar_url,
                header_url,
                is_private,
                premium_until,
                follower_count,
                following_count,
                points_total,
                points_active,
                created_at,
                settings,
                bio
                """
            )
            .eq("id", value: userID)
            .limit(1)
            .execute()
            .value

        guard let profile = profiles.first else {
            throw ProfileServiceError.profileNotFound
        }

        return profile
    }

    func searchProfiles(query: String) async throws -> [DatabaseProfile] {
        let pattern = "%\(query)%"
        let profiles: [DatabaseProfile] = try await client
            .from("profiles")
            .select(
                """
                id,
                username,
                display_name,
                avatar_url,
                header_url,
                is_private,
                premium_until,
                follower_count,
                following_count,
                points_total,
                points_active,
                created_at,
                settings,
                bio
                """
            )
            .or("username.ilike.\(pattern),display_name.ilike.\(pattern)")
            .limit(30)
            .execute()
            .value

        return profiles
    }

    func deleteAccount(userID: UUID) async throws {
        // Delete the profile row first
        try await client
            .from("profiles")
            .delete()
            .eq("id", value: userID)
            .execute()
    }
    //ch-4/7---------------------------
    func updateProfile(userID: UUID, update: ProfileUpdate) async throws {
        try await client
            .from("profiles")
            .update(update)
            .eq("id", value: userID)
            .execute()
    }

    func uploadImage(imageData: Data, path: String) async throws -> String {
        try await client.storage
            .from("avatars")
            .upload(
                path,
                data: imageData,
                options: FileOptions(contentType: "image/jpeg", upsert: true)
            )

        let publicURL = try client.storage
            .from("avatars")
            .getPublicURL(path: path)

        return publicURL.absoluteString + "?t=\(Date().timeIntervalSince1970)"
    }
    //-------------------------------------
}

enum ProfileServiceError: LocalizedError {
    case profileNotFound

    var errorDescription: String? {
        switch self {
        case .profileNotFound:
            return "Profile not found."
        }
    }
}

