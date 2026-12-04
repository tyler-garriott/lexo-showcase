//
//  ProfileDetailView.swift
//  lexo
//
//  Another user's profile (or own profile viewed from search).
//  Uses UnifiedProfileHeader + 3 underline tabs:
//    1. Overview  — stats grid, currently reading, recent posts preview
//    2. Posts     — full post feed
//    3. Books     — shelves (currently reading, readlist, read)
//

import SwiftUI
import Supabase
import Charts

struct ProfileDetailView: View {
    let profile: DatabaseProfile
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var liveProfile: DatabaseProfile?
    @State private var isFollowing = false
    @State private var isLoadingFollow = false
    @State private var selectedTab: OtherProfileTab = .overview
    @State private var userPosts: [SupabasePostService.FeedPost] = []
    @State private var isLoadingPosts = false
    @State private var likedPostIDs: Set<UUID> = []
    @State private var localLikeCounts: [UUID: Int] = [:]
    @State private var likeInFlightPostIDs: Set<UUID> = []
    @State private var selectedPost: SupabasePostService.FeedPost?
    @State private var shelfBooks: [DatabaseShelfBook] = []
    @State private var isLoadingShelf = false
    @State private var booksReadCount: Int = 0

    private let followService = SupabaseFollowService()
    private let profileService = SupabaseProfileService()
    private let postService = SupabasePostService()
    private let userBookService = SupabaseUserBookService()

    private var displayProfile: DatabaseProfile {
        liveProfile ?? profile
    }

    private var isOwnProfile: Bool {
        authViewModel.user?.id == profile.id
    }

    private var currentlyReadingBooks: [DatabaseShelfBook] {
        shelfBooks.filter { $0.status == .reading }
    }

    private var readlistBooks: [DatabaseShelfBook] {
        shelfBooks.filter { $0.status == .readlist }
    }

    private var readBooks: [DatabaseShelfBook] {
        shelfBooks.filter { $0.status == .read }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                UnifiedProfileHeader(
                    profile: displayProfile,
                    isOwnProfile: isOwnProfile,
                    isFollowing: $isFollowing,
                    booksReadCount: booksReadCount,
                    onFollowTapped: {
                        Task { await toggleFollow() }
                    }
                )

                UnderlineTabPicker(selection: $selectedTab)

                // Tab content
                Group {
                    switch selectedTab {
                    case .overview:
                        overviewTab
                    case .posts:
                        postsTab
                    case .books:
                        booksTab
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .refreshable {
            await loadProfile()
            await loadPosts()
            await loadShelfBooks()
        }
        .background(.backgroundPrimary)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: ProfileDestination.self) { destination in
            switch destination {
            case .post(let postID):
                if let post = userPosts.first(where: { $0.id == postID }) {
                    PostDetailView(
                        post: post,
                        isLiked: likedPostIDs.contains(post.id),
                        likeCount: localLikeCounts[post.id] ?? post.likeCount ?? 0,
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
                            userPosts.removeAll { $0.id == post.id }
                            localLikeCounts.removeValue(forKey: post.id)
                            likedPostIDs.remove(post.id)
                        }
                    )
                }
            case .book(let openLibraryBook):
                BookDetailView(book: openLibraryBook)
            }
        }
        .task {
            await loadProfile()
            await loadPosts()
            await loadShelfBooks()
            guard let myID = authViewModel.user?.id, !isOwnProfile else { return }
            do {
                isFollowing = try await followService.isFollowing(
                    followerID: myID,
                    followingID: profile.id
                )
            } catch {
                print("[FollowService] Failed to check follow status: \(error)")
            }
        }
    }

    // MARK: - Overview Tab

    private var overviewTab: some View {
        VStack(spacing: 16) {
            // Stats grid
            ProfileStatsGrid(stats: ProfileStats(
                accountCreatedAt: Calendar.current.date(byAdding: .year, value: -2, to: Date()) ?? Date(),
                booksRead: readBooks.count,
                points: displayProfile.pointsTotal,
                averageDaysToFinish: 0,
                readingLogs: []
            ))

            // Currently reading section
            if !currentlyReadingBooks.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(currentlyReadingBooks) { shelfBook in
                                let book = shelfBook.books
                                let saved = SavedBook(from: shelfBook)
                                NavigationLink(value: ProfileDestination.book(saved.asOpenLibraryBook)) {
                                    VStack(spacing: 6) {
                                        BookCoverView(
                                            source: CoverSource.from(urlString: book.primaryCoverURL),
                                            title: book.title,
                                            author: book.author ?? "",
                                            size: .medium,
                                            width: 72,
                                            showOverlay: true,
                                            cornerRadius: 4,
                                            showShadow: true
                                        )
                                        Text(book.title)
                                            .font(.system(size: 11, design: .rounded))
                                            .foregroundStyle(Color(.textSecondary))
                                            .lineLimit(1)
                                            .frame(width: 72)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                }
                .padding(14)
                .background(Color(.backgroundSecondary))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            // Recent posts preview
            if !userPosts.isEmpty {
                HStack {
                    Spacer()
                    Button {
                        selectedTab = .posts
                    } label: {
                        Text("See all posts")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.accent)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 32)
    }

    // MARK: - Posts Tab

    private var postsTab: some View {
        LazyVStack(spacing: 12) {
            if isLoadingPosts {
                ProgressView()
                    .padding(.top, 20)
            } else if userPosts.isEmpty {
                Text("No posts yet")
                    .font(.system(size: 14, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.top, 20)
            } else {
                ForEach(userPosts) { post in
                    Button {
                        selectedPost = post
                    } label: {
                        PostCardView(
                            post: post,
                            isLiked: likedPostIDs.contains(post.id),
                            likeCount: localLikeCounts[post.id] ?? post.likeCount ?? 0,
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
                    }
                    .buttonStyle(.plain)

                    if post.id != userPosts.last?.id {
                        Divider()
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 32)
        .navigationDestination(item: $selectedPost) { post in
            PostDetailView(
                post: post,
                isLiked: likedPostIDs.contains(post.id),
                likeCount: localLikeCounts[post.id] ?? post.likeCount ?? 0,
                onLikeTapped: { Task { await toggleLike(for: post) } },
                likeDisabled: likeInFlightPostIDs.contains(post.id),
                displayName: displayName(for: post),
                profileInitial: profileInitial(for: post),
                timestampText: displayTimestamp(for: post),
                timestampAccessibilityText: displayTimestampAccessible(for: post),
                avatarURL: post.profile?.avatarURL,
                onDelete: { Task { await deletePost(post) } }
            )
        }
    }

    // MARK: - Books Tab

    @State private var booksTabWidth: CGFloat = 0

    private var booksTab: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Currently Reading
            bookSection(
                title: "Currently Reading",
                icon: "book.fill",
                books: currentlyReadingBooks,
                emptyMessage: "Not reading anything right now",
                availableWidth: booksTabWidth
            )

            // Readlist
            bookSection(
                title: "Readlist",
                icon: "bookmark.fill",
                books: readlistBooks,
                emptyMessage: "No books on their readlist",
                availableWidth: booksTabWidth
            )

            // Read
            bookSection(
                title: "Read",
                icon: "checkmark.circle.fill",
                books: readBooks,
                emptyMessage: "No books marked as read",
                availableWidth: booksTabWidth
            )
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 32)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            booksTabWidth = newWidth
        }
    }

    private func bookSection(title: String, icon: String, books: [DatabaseShelfBook], emptyMessage: String, availableWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(title.uppercased())
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(.textSecondary))
                    .kerning(0.5)
                Spacer()
                Text("\(books.count)")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(.textTertiary))
            }

            if isLoadingShelf {
                ProgressView().padding(.top, 8)
            } else if books.isEmpty {
                Text(emptyMessage)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
            } else if availableWidth > 0 {
                let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 3)
                let contentWidth = availableWidth - 32 // account for .padding(.horizontal, 16)
                let coverWidth = (contentWidth - 28) / 3
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(books) { shelfBook in
                        let book = shelfBook.books
                        let saved = SavedBook(from: shelfBook)
                        NavigationLink(value: ProfileDestination.book(saved.asOpenLibraryBook)) {
                            BookCoverView(
                                source: CoverSource.from(urlString: book.primaryCoverURL),
                                title: book.title,
                                author: book.author ?? "Unknown",
                                size: .medium,
                                width: coverWidth,
                                showOverlay: true,
                                cornerRadius: 4,
                                showShadow: true
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Data Loading

    private func loadProfile() async {
        do {
            liveProfile = try await profileService.fetchProfile(for: profile.id)
        } catch {
            print("[ProfileDetailView] Failed to refresh profile: \(error)")
        }
    }

    private func loadPosts() async {
        isLoadingPosts = true
        defer { isLoadingPosts = false }

        do {
            userPosts = try await postService.fetchUserPosts(userID: profile.id)
            localLikeCounts = Dictionary(uniqueKeysWithValues: userPosts.map { ($0.id, $0.likeCount ?? 0) })
            if let myID = authViewModel.user?.id {
                likedPostIDs = try await postService.fetchLikedPostIDs(for: myID)
            }
        } catch {
            print("[ProfileDetailView] Failed to load posts: \(error)")
        }
    }

    private func loadShelfBooks() async {
        isLoadingShelf = true
        defer { isLoadingShelf = false }

        do {
            shelfBooks = try await userBookService.fetchShelfBooks(userID: profile.id)
            booksReadCount = shelfBooks.filter { $0.status == .read }.count
        } catch {
            print("[ProfileDetailView] Failed to load shelf books: \(error)")
        }
    }

    private func toggleFollow() async {
        guard let myID = authViewModel.user?.id else { return }
        guard !isLoadingFollow else { return }

        isLoadingFollow = true
        defer { isLoadingFollow = false }

        let wasFollowing = isFollowing
        isFollowing.toggle()

        do {
            if wasFollowing {
                try await followService.unfollow(followerID: myID, followingID: profile.id)
            } else {
                try await followService.follow(followerID: myID, followingID: profile.id)
            }
            await loadProfile()
        } catch {
            isFollowing = wasFollowing
            print("[FollowService] Toggle failed: \(error)")
        }
    }

    private func deletePost(_ post: SupabasePostService.FeedPost) async {
        do {
            try await postService.deletePost(postID: post.id)
            userPosts.removeAll { $0.id == post.id }
            localLikeCounts.removeValue(forKey: post.id)
            likedPostIDs.remove(post.id)
        } catch {
            print("[ProfileDetailView] Delete post failed: \(error)")
        }
    }

    private func toggleLike(for post: SupabasePostService.FeedPost) async {
        guard let userID = authViewModel.user?.id else { return }
        guard !likeInFlightPostIDs.contains(post.id) else { return }

        likeInFlightPostIDs.insert(post.id)
        defer { likeInFlightPostIDs.remove(post.id) }

        let wasLiked = likedPostIDs.contains(post.id)
        let originalCount = localLikeCounts[post.id] ?? post.likeCount ?? 0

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
