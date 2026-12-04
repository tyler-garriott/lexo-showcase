//
//  FeedView.swift
//  lexo
//
//  Paginated feed of PostCardViews using keyset pagination on created_at.
//

import SwiftUI
import Auth

struct FeedView: View {
    @EnvironmentObject var authViewModel: AuthViewModel

    @State private var posts: [SupabasePostService.FeedPost] = []
    @State private var likedPostIDs: Set<UUID> = []
    @State private var localLikeCounts: [UUID: Int] = [:]
    @State private var likeInFlightPostIDs: Set<UUID> = []
    @State private var isLoadingInitial = false
    @State private var isLoadingMore = false
    @State private var hasMore = true
    @State private var feedError: String?
    @State private var selectedPost: SupabasePostService.FeedPost?
    @State private var isShowingPostDetail = false

    private let postService = SupabasePostService()

    var body: some View {
        LazyVStack(spacing: 10) {
            if isLoadingInitial {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else if let feedError {
                Text(feedError)
                    .font(.system(size: 14))
                    .foregroundStyle(Color(.textSecondary))
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else if posts.isEmpty {
                Text("No posts yet")
                    .font(.system(size: 14))
                    .foregroundStyle(Color(.textSecondary))
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                ForEach(Array(posts.enumerated()), id: \.element.id) { index, post in
                    postCard(post)
                        .onAppear {
                            if post.id == posts.last?.id {
                                Task { await loadMore() }
                            }
                        }

                    if index < posts.count - 1 {
                        Divider()
                    }
                }

                if isLoadingMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
            }
        }
        .task {
            await loadFeed()
        }
        .navigationDestination(isPresented: $isShowingPostDetail) {
            if let post = selectedPost {
                PostDetailView(
                    post: post,
                    isLiked: likedPostIDs.contains(post.id),
                    likeCount: localLikeCount(for: post),
                    onLikeTapped: {
                        Task { await toggleLike(for: post) }
                    },
                    likeDisabled: likeInFlightPostIDs.contains(post.id),
                    displayName: displayName(for: post),
                    profileInitial: profileInitial(for: post),
                    timestampText: displayTimestamp(for: post),
                    timestampAccessibilityText: displayTimestampAccessible(for: post),
                    avatarURL: post.profile?.avatarURL,
                    onDelete: {
                        posts.removeAll { $0.id == post.id }
                        localLikeCounts.removeValue(forKey: post.id)
                        likedPostIDs.remove(post.id)
                    }
                )
            }
        }
    }

    // MARK: - Post Card

    private func postCard(_ post: SupabasePostService.FeedPost) -> some View {
        PostCardView(
            post: post,
            isLiked: likedPostIDs.contains(post.id),
            likeCount: localLikeCount(for: post),
            onLikeTapped: {
                Task { await toggleLike(for: post) }
            },
            likeDisabled: likeInFlightPostIDs.contains(post.id),
            displayName: displayName(for: post),
            profileInitial: profileInitial(for: post),
            timestampText: displayTimestamp(for: post),
            timestampAccessibilityText: displayTimestampAccessible(for: post),
            avatarURL: post.profile?.avatarURL,
            postUserID: post.userID,
            isOwned: post.userID == authViewModel.user?.id,
            onDelete: { Task { await deletePost(post) } }
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedPost = post
            isShowingPostDetail = true
        }
    }

    // MARK: - Data Loading

    private func loadFeed() async {
        guard !isLoadingInitial else { return }
        isLoadingInitial = true
        feedError = nil

        defer { isLoadingInitial = false }

        do {
            let fetched = try await postService.fetchHomePosts()
            posts = fetched
            hasMore = fetched.count >= 20
            localLikeCounts = Dictionary(uniqueKeysWithValues: fetched.map { ($0.id, $0.likeCount ?? 0) })

            if let userID = authViewModel.user?.id {
                likedPostIDs = try await postService.fetchLikedPostIDs(for: userID)
            }
        } catch {
            feedError = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard !isLoadingMore, hasMore else { return }
        guard let cursor = posts.last?.createdAt else { return }

        isLoadingMore = true
        defer { isLoadingMore = false }

        do {
            let fetched = try await postService.fetchHomePosts(before: cursor)
            posts.append(contentsOf: fetched)
            hasMore = fetched.count >= 20

            for post in fetched {
                localLikeCounts[post.id] = post.likeCount ?? 0
            }
        } catch {
            print("[FeedView] Load more failed: \(error)")
        }
    }

    // MARK: - Delete Post

    private func deletePost(_ post: SupabasePostService.FeedPost) async {
        do {
            try await postService.deletePost(postID: post.id)
            posts.removeAll { $0.id == post.id }
            localLikeCounts.removeValue(forKey: post.id)
            likedPostIDs.remove(post.id)
        } catch {
            print("[FeedView] Delete post failed: \(error)")
        }
    }

    // MARK: - Like Toggle

    private func toggleLike(for post: SupabasePostService.FeedPost) async {
        guard let userID = authViewModel.user?.id else { return }
        guard !likeInFlightPostIDs.contains(post.id) else { return }

        likeInFlightPostIDs.insert(post.id)
        defer { likeInFlightPostIDs.remove(post.id) }

        let wasLiked = likedPostIDs.contains(post.id)
        let originalCount = localLikeCount(for: post)

        if wasLiked {
            likedPostIDs.remove(post.id)
            localLikeCounts[post.id] = max(0, originalCount - 1)
        } else {
            likedPostIDs.insert(post.id)
            localLikeCounts[post.id] = originalCount + 1
        }

        do {
            if wasLiked {
                try await postService.unlikePost(postID: post.id, userID: userID)
            } else {
                try await postService.likePost(postID: post.id, userID: userID)
            }
        } catch {
            if wasLiked {
                likedPostIDs.insert(post.id)
            } else {
                likedPostIDs.remove(post.id)
            }
            localLikeCounts[post.id] = originalCount
        }
    }

    // MARK: - Helpers

    private func localLikeCount(for post: SupabasePostService.FeedPost) -> Int {
        localLikeCounts[post.id] ?? post.likeCount ?? 0
    }

    private func displayName(for post: SupabasePostService.FeedPost) -> String {
        PostDisplayName.name(for: post)
    }

    private func profileInitial(for post: SupabasePostService.FeedPost) -> String {
        PostDisplayName.initial(for: post)
    }

    private func displayTimestamp(for post: SupabasePostService.FeedPost) -> String {
        PostTimestamp.compact(from: post.createdAt)
    }

    private func displayTimestampAccessible(for post: SupabasePostService.FeedPost) -> String {
        PostTimestamp.accessible(from: post.createdAt)
    }
}
