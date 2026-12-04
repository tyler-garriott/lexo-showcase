//
//  SupabasePostService.swift
//  lexo
//
//  Created by Tyler Garriott on 3/25/26.
//

import Foundation
import Supabase

final class SupabasePostService {
    private let client = SupabaseManager.shared.client

    struct PostInsert: Encodable {
        let user_id: UUID
        let type: String
        let content: String?
        let book_id: UUID?
        let list_id: UUID?
        let reading_event_id: UUID?
        let rating: Double?
    }

    struct CommentInsert: Encodable {
        let user_id: UUID
        let post_id: UUID
        let list_id: UUID?
        let content: String
        let parent_id: UUID?
    }

    struct LikeInsert: Encodable {
        let user_id: UUID
        let post_id: UUID?
        let comment_id: UUID?
        let list_id: UUID?
    }

    struct LikedPostRow: Decodable {
        let postID: UUID

        enum CodingKeys: String, CodingKey {
            case postID = "post_id"
        }
    }

    struct FeedProfile: Decodable {
        let username: String
        let displayName: String?
        let avatarURL: String?

        enum CodingKeys: String, CodingKey {
            case username
            case displayName = "display_name"
            case avatarURL = "avatar_url"
        }
    }

    struct FeedBook: Decodable {
        let id: UUID
        let title: String
        let author: String?
        let primaryCoverURL: String?

        enum CodingKeys: String, CodingKey {
            case id
            case title
            case author
            case primaryCoverURL = "primary_cover_url"
        }
    }

    struct FeedReadingEvent: Decodable {
        let id: UUID
        let progressUnit: String
        let progressValue: Double
        let progressMax: Double

        var fraction: Double {
            guard progressMax > 0 else { return 0 }
            return min(max(progressValue / progressMax, 0), 1)
        }

        enum CodingKeys: String, CodingKey {
            case id
            case progressUnit = "progress_unit"
            case progressValue = "progress_value"
            case progressMax = "progress_max"
        }
    }

    struct FeedPost: Decodable, Identifiable, Hashable {
        static func == (lhs: FeedPost, rhs: FeedPost) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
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
        let profile: FeedProfile?
        let book: FeedBook?
        let readingEvent: FeedReadingEvent?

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
            case profile = "profiles"
            case book = "books"
            case readingEvent = "reading_events"
        }
    }

    struct FeedComment: Decodable, Identifiable {
        let id: UUID
        let userID: UUID
        let postID: UUID
        let listID: UUID?
        let parentID: UUID?
        let createdAt: String?
        let updatedAt: String?
        let likeCount: Int?
        let content: String
        let profile: FeedProfile?

        enum CodingKeys: String, CodingKey {
            case id
            case userID = "user_id"
            case postID = "post_id"
            case listID = "list_id"
            case parentID = "parent_id"
            case createdAt = "created_at"
            case updatedAt = "updated_at"
            case likeCount = "like_count"
            case content
            case profile = "profiles"
        }
    }

    private struct PostLikeCountUpdate: Encodable {
        let like_count: Int
    }

    private struct PostCommentCountUpdate: Encodable {
        let comment_count: Int
    }

    private struct PostCommentCountRow: Decodable {
        let commentCount: Int?

        enum CodingKeys: String, CodingKey {
            case commentCount = "comment_count"
        }
    }

    private struct PostLikeCountRow: Decodable {
        let likeCount: Int?

        enum CodingKeys: String, CodingKey {
            case likeCount = "like_count"
        }
    }

    private static let postSelectColumns = """
        id,
        user_id,
        type,
        created_at,
        updated_at,
        like_count,
        comment_count,
        content,
        book_id,
        list_id,
        reading_event_id,
        rating
    """

    private static let feedSelectColumns = """
        id,
        user_id,
        type,
        created_at,
        updated_at,
        like_count,
        comment_count,
        content,
        book_id,
        list_id,
        reading_event_id,
        rating,
        profiles(
            username,
            display_name,
            avatar_url
        ),
        books(
            id,
            title,
            author,
            primary_cover_url
        ),
        reading_events(
            id,
            progress_unit,
            progress_value,
            progress_max
        )
    """

    func createBookPost(userID: UUID, bookID: UUID, content: String) async throws -> DatabasePost {
        let payload = PostInsert(
            user_id: userID,
            type: "review",
            content: content,
            book_id: bookID,
            list_id: nil,
            reading_event_id: nil,
            rating: nil
        )

        let inserted: [DatabasePost] = try await client
            .from("posts")
            .insert(payload)
            .select(Self.postSelectColumns)
            .execute()
            .value

        guard let post = inserted.first else {
            throw NSError(
                domain: "SupabasePostService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to insert post into Supabase"]
            )
        }

        return post
    }

    func createPost(
        userID: UUID,
        type: PostType,
        bookID: UUID?,
        readingEventID: UUID? = nil,
        content: String? = nil,
        rating: Double? = nil
    ) async throws -> DatabasePost {
        let payload = PostInsert(
            user_id: userID,
            type: type.rawValue,
            content: content,
            book_id: bookID,
            list_id: nil,
            reading_event_id: readingEventID,
            rating: rating
        )

        let inserted: [DatabasePost] = try await client
            .from("posts")
            .insert(payload)
            .select(Self.postSelectColumns)
            .execute()
            .value

        guard let post = inserted.first else {
            throw NSError(
                domain: "SupabasePostService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to insert post"]
            )
        }

        return post
    }

    func fetchHomePosts() async throws -> [FeedPost] {
        let posts: [FeedPost] = try await client
            .from("posts")
            .select(Self.feedSelectColumns)
            .order("created_at", ascending: false)
            .limit(20)
            .execute()
            .value

        return posts
    }

    func fetchHomePosts(before cursor: String) async throws -> [FeedPost] {
        let posts: [FeedPost] = try await client
            .from("posts")
            .select(Self.feedSelectColumns)
            .lt("created_at", value: cursor)
            .order("created_at", ascending: false)
            .limit(20)
            .execute()
            .value

        return posts
    }

    func fetchUserPosts(userID: UUID) async throws -> [FeedPost] {
        let posts: [FeedPost] = try await client
            .from("posts")
            .select(Self.feedSelectColumns)
            .eq("user_id", value: userID)
            .order("created_at", ascending: false)
            .execute()
            .value

        return posts
    }

    private static let commentSelectColumns = """
        id,
        user_id,
        post_id,
        list_id,
        parent_id,
        created_at,
        updated_at,
        like_count,
        content,
        profiles(
            username,
            display_name,
            avatar_url
        )
    """

    func fetchComments(for postID: UUID) async throws -> [FeedComment] {
        let comments: [FeedComment] = try await client
            .from("comments")
            .select(Self.commentSelectColumns)
            .eq("post_id", value: postID)
            .order("created_at", ascending: true)
            .execute()
            .value

        return comments
    }

    func createComment(postID: UUID, userID: UUID, content: String, parentID: UUID? = nil) async throws -> DatabaseComment {
        let payload = CommentInsert(
            user_id: userID,
            post_id: postID,
            list_id: nil,
            content: content,
            parent_id: parentID
        )

        let inserted: [DatabaseComment] = try await client
            .from("comments")
            .insert(payload)
            .select("""
                id,
                user_id,
                post_id,
                list_id,
                parent_id,
                created_at,
                updated_at,
                like_count,
                content
            """)
            .execute()
            .value

        guard let comment = inserted.first else {
            throw NSError(
                domain: "SupabasePostService",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Failed to insert comment into Supabase"]
            )
        }

        let currentCount = try await currentCommentCount(for: postID)

        try await client
            .from("posts")
            .update(PostCommentCountUpdate(comment_count: currentCount + 1))
            .eq("id", value: postID)
            .execute()

        return comment
    }
    //---------
    func fetchLikedPostIDs(for userID: UUID) async throws -> Set<UUID> {
        let rows: [LikedPostRow] = try await client
            .from("likes")
            .select("post_id")
            .eq("user_id", value: userID)
            .not("post_id", operator: .is, value: "null")
            .execute()
            .value

        return Set(rows.map(\.postID))
    }

    func likePost(postID: UUID, userID: UUID) async throws {
        let payload = LikeInsert(
            user_id: userID,
            post_id: .some(postID),
            comment_id: nil,
            list_id: nil
        )

        let currentCount = try await currentLikeCount(for: postID)

        try await client
            .from("likes")
            .insert(payload)
            .execute()

        let updatedCount = currentCount + 1

        try await client
            .from("posts")
            .update(PostLikeCountUpdate(like_count: updatedCount))
            .eq("id", value: postID)
            .execute()
    }

    func unlikePost(postID: UUID, userID: UUID) async throws {
        let currentCount = try await currentLikeCount(for: postID)

        try await client
            .from("likes")
            .delete()
            .eq("user_id", value: userID)
            .eq("post_id", value: postID)
            .execute()

        let updatedCount = max(0, currentCount - 1)

        try await client
            .from("posts")
            .update(PostLikeCountUpdate(like_count: updatedCount))
            .eq("id", value: postID)
            .execute()
    }

    // MARK: - Comment Likes

    private struct LikedCommentRow: Decodable {
        let commentID: UUID

        enum CodingKeys: String, CodingKey {
            case commentID = "comment_id"
        }
    }

    private struct CommentLikeCountRow: Decodable {
        let likeCount: Int?

        enum CodingKeys: String, CodingKey {
            case likeCount = "like_count"
        }
    }

    private struct CommentLikeCountUpdate: Encodable {
        let like_count: Int
    }

    private struct CommentIDRow: Decodable {
        let id: UUID
    }

    func fetchLikedCommentIDs(for userID: UUID, postID: UUID) async throws -> Set<UUID> {
        let commentIDs: [CommentIDRow] = try await client
            .from("comments")
            .select("id")
            .eq("post_id", value: postID)
            .execute()
            .value

        guard !commentIDs.isEmpty else { return [] }

        let rows: [LikedCommentRow] = try await client
            .from("likes")
            .select("comment_id")
            .eq("user_id", value: userID)
            .in("comment_id", values: commentIDs.map(\.id.uuidString))
            .execute()
            .value

        return Set(rows.map(\.commentID))
    }

    func likeComment(commentID: UUID, userID: UUID) async throws {
        let payload = LikeInsert(
            user_id: userID,
            post_id: nil,
            comment_id: commentID,
            list_id: nil
        )

        try await client
            .from("likes")
            .insert(payload)
            .execute()

        let currentCount = try await currentCommentLikeCount(for: commentID)

        try await client
            .from("comments")
            .update(CommentLikeCountUpdate(like_count: currentCount + 1))
            .eq("id", value: commentID)
            .execute()
    }

    func unlikeComment(commentID: UUID, userID: UUID) async throws {
        let currentCount = try await currentCommentLikeCount(for: commentID)

        try await client
            .from("likes")
            .delete()
            .eq("user_id", value: userID)
            .eq("comment_id", value: commentID)
            .execute()

        try await client
            .from("comments")
            .update(CommentLikeCountUpdate(like_count: max(0, currentCount - 1)))
            .eq("id", value: commentID)
            .execute()
    }

    private func currentCommentLikeCount(for commentID: UUID) async throws -> Int {
        let rows: [CommentLikeCountRow] = try await client
            .from("comments")
            .select("like_count")
            .eq("id", value: commentID)
            .limit(1)
            .execute()
            .value

        return rows.first?.likeCount ?? 0
    }

    // MARK: - Delete Comment

    private struct CommentParentRow: Decodable {
        let id: UUID
        let parentID: UUID?

        enum CodingKeys: String, CodingKey {
            case id
            case parentID = "parent_id"
        }
    }

    func deleteComment(commentID: UUID, postID: UUID) async throws {
        let allComments: [CommentParentRow] = try await client
            .from("comments")
            .select("id, parent_id")
            .eq("post_id", value: postID)
            .execute()
            .value

        let countBefore = allComments.count
        let toDelete = Self.collectSubtreeIDs(rootID: commentID, allComments: allComments)

        if !toDelete.isEmpty {
            try await client
                .from("likes")
                .delete()
                .in("comment_id", values: toDelete.map(\.uuidString))
                .execute()
        }

        try await client
            .from("comments")
            .delete()
            .eq("id", value: commentID)
            .execute()

        let newCount = max(0, countBefore - toDelete.count)
        try await client
            .from("posts")
            .update(PostCommentCountUpdate(comment_count: newCount))
            .eq("id", value: postID)
            .execute()
    }

    private static func collectSubtreeIDs(rootID: UUID, allComments: [CommentParentRow]) -> [UUID] {
        var childrenMap: [UUID: [UUID]] = [:]
        for c in allComments {
            if let pid = c.parentID {
                childrenMap[pid, default: []].append(c.id)
            }
        }

        var result: [UUID] = []
        var queue: [UUID] = [rootID]
        while !queue.isEmpty {
            let current = queue.removeFirst()
            result.append(current)
            if let kids = childrenMap[current] {
                queue.append(contentsOf: kids)
            }
        }
        return result
    }

    // MARK: - Delete Post

    func deletePost(postID: UUID) async throws {
        let commentRows: [CommentIDRow] = try await client
            .from("comments")
            .select("id")
            .eq("post_id", value: postID)
            .execute()
            .value

        if !commentRows.isEmpty {
            try await client
                .from("likes")
                .delete()
                .in("comment_id", values: commentRows.map(\.id.uuidString))
                .execute()
        }

        try await client
            .from("likes")
            .delete()
            .eq("post_id", value: postID)
            .execute()

        try await client
            .from("comments")
            .delete()
            .eq("post_id", value: postID)
            .execute()

        try await client
            .from("posts")
            .delete()
            .eq("id", value: postID)
            .execute()
    }

    // MARK: - Reviews

    func fetchUserReview(userID: UUID, bookID: UUID) async throws -> DatabasePost? {
        let rows: [DatabasePost] = try await client
            .from("posts")
            .select(Self.postSelectColumns)
            .eq("user_id", value: userID)
            .eq("book_id", value: bookID)
            .eq("type", value: PostType.review.rawValue)
            .order("created_at", ascending: false)
            .limit(1)
            .execute()
            .value

        return rows.first
    }

    /// Fetch all review ratings for a given book (all users).
    func fetchBookReviewRatings(bookID: UUID) async throws -> [Double] {
        struct RatingRow: Decodable {
            let rating: Double?
        }

        let rows: [RatingRow] = try await client
            .from("posts")
            .select("rating")
            .eq("book_id", value: bookID)
            .eq("type", value: PostType.review.rawValue)
            .not("rating", operator: .is, value: "null")
            .execute()
            .value

        return rows.compactMap(\.rating)
    }

    func updateReview(postID: UUID, rating: Double, content: String?) async throws {
        struct ReviewUpdate: Encodable {
            let rating: Double
            let content: String?
        }

        try await client
            .from("posts")
            .update(ReviewUpdate(rating: rating, content: content))
            .eq("id", value: postID)
            .execute()
    }

    private func currentLikeCount(for postID: UUID) async throws -> Int {
        let rows: [PostLikeCountRow] = try await client
            .from("posts")
            .select("like_count")
            .eq("id", value: postID)
            .limit(1)
            .execute()
            .value

        return rows.first?.likeCount ?? 0
    }

    private func currentCommentCount(for postID: UUID) async throws -> Int {
        let rows: [PostCommentCountRow] = try await client
            .from("posts")
            .select("comment_count")
            .eq("id", value: postID)
            .limit(1)
            .execute()
            .value

        return rows.first?.commentCount ?? 0
    }
}
