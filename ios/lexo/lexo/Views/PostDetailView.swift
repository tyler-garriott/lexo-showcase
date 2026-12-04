//
//  PostDetailView.swift
//  lexo
//
//  Created by Tyler Garriott on 4/6/26.
//

import SwiftUI
import Auth

// MARK: - Comment Tree Model

final class CommentNode: Identifiable {
    let comment: SupabasePostService.FeedComment
    var children: [CommentNode]

    var id: UUID { comment.id }

    var descendantCount: Int {
        children.reduce(0) { $0 + 1 + $1.descendantCount }
    }

    init(comment: SupabasePostService.FeedComment, children: [CommentNode] = []) {
        self.comment = comment
        self.children = children
    }

    /// Builds a flat two-level tree: top-level comments and their replies.
    /// Any deeply-nested replies are hoisted up as direct children of the
    /// nearest top-level ancestor so the UI only needs depth 0 and 1.
    static func buildTree(from comments: [SupabasePostService.FeedComment]) -> [CommentNode] {
        let byID = Dictionary(uniqueKeysWithValues: comments.map { ($0.id, $0) })

        func topLevelAncestor(of comment: SupabasePostService.FeedComment) -> UUID? {
            var current = comment
            while let pid = current.parentID, let parent = byID[pid] {
                if parent.parentID == nil { return parent.id }
                current = parent
            }
            return nil
        }

        var rootNodes: [CommentNode] = []
        var rootMap: [UUID: CommentNode] = [:]

        for comment in comments where comment.parentID == nil {
            let node = CommentNode(comment: comment)
            rootNodes.append(node)
            rootMap[comment.id] = node
        }

        for comment in comments where comment.parentID != nil {
            let node = CommentNode(comment: comment)
            if let rootID = topLevelAncestor(of: comment), let root = rootMap[rootID] {
                root.children.append(node)
            } else if let directParent = comment.parentID, let root = rootMap[directParent] {
                root.children.append(node)
            } else {
                rootNodes.append(node)
            }
        }

        return rootNodes
    }
}

// MARK: - PostDetailView

struct PostDetailView: View {
    let post: SupabasePostService.FeedPost
    let isLiked: Bool
    let likeCount: Int
    let onLikeTapped: () -> Void
    let likeDisabled: Bool
    let displayName: String
    let profileInitial: String
    let timestampText: String
    let timestampAccessibilityText: String
    let avatarURL: String?
    var onDelete: (() -> Void)?

    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isComposerFocused: Bool

    @State private var commentTree: [CommentNode] = []
    @State private var flatComments: [SupabasePostService.FeedComment] = []
    @State private var commentText = ""
    @State private var isLoadingComments = false
    @State private var isSubmittingComment = false
    @State private var commentsError: String?
    @State private var showDeleteAlert = false

    @State private var likedCommentIDs: Set<UUID> = []
    @State private var localCommentLikeCounts: [UUID: Int] = [:]
    @State private var commentLikeInFlight: Set<UUID> = []

    @State private var replyingTo: SupabasePostService.FeedComment?

    @State private var commentToDelete: SupabasePostService.FeedComment?
    @State private var showDeleteCommentAlert = false

    private let postService = SupabasePostService()
    private let bookService = SupabaseBookService()

    @State private var navigateToBook: OpenLibraryBook?
    @State private var isLoadingBook = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Enlarged user row for detail view
                detailUserRow

                if let book = post.book {
                    Button {
                        Task { await loadAndNavigateToBook(book) }
                    } label: {
                        detailBookStrip(book: book)
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoadingBook)
                }

                if let content = post.content, !content.isEmpty {
                    Text(content)
                        .font(.system(size: 16))
                        .lineSpacing(6)
                        .foregroundStyle(Color(.textPrimary))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }

                detailInteractionBar

                Divider()

                commentsSection
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
        }
        .background(Color(.backgroundPrimary))
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Divider()
                commentComposer
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
            .background(Color(.backgroundPrimary))
        }
        .navigationTitle("Post")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete post?", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) {
                Task {
                    do {
                        try await postService.deletePost(postID: post.id)
                        onDelete?()
                        dismiss()
                    } catch {
                        print("[PostDetailView] Delete failed: \(error)")
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This post will be permanently removed.")
        }
        .alert("Delete comment?", isPresented: $showDeleteCommentAlert) {
            Button("Delete", role: .destructive) {
                if let comment = commentToDelete {
                    Task { await performDeleteComment(comment) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let comment = commentToDelete {
                let count = countDescendants(of: comment.id)
                if count > 0 {
                    Text("This will delete this comment and \(count) \(count == 1 ? "reply" : "replies").")
                } else {
                    Text("This comment will be permanently removed.")
                }
            }
        }
        .navigationDestination(item: $navigateToBook) { book in
            BookDetailView(book: book)
        }
        .task {
            await loadComments()
        }
    }

    private func loadAndNavigateToBook(_ feedBook: SupabasePostService.FeedBook) async {
        isLoadingBook = true
        defer { isLoadingBook = false }

        do {
            if let dbBook = try await bookService.fetchBookByID(feedBook.id) {
                navigateToBook = dbBook.asOpenLibraryBook
            }
        } catch {
            print("[PostDetailView] Failed to load book: \(error)")
        }
    }

    // MARK: - Enlarged Detail Components

    private var detailUserRow: some View {
        HStack(spacing: 10) {
            NavigationLink {
                ProfileDetailView(
                    profile: DatabaseProfile(
                        id: post.userID,
                        username: displayName,
                        displayName: displayName,
                        avatarURL: avatarURL,
                        headerURL: nil,
                        isPrivate: false,
                        premiumUntil: nil,
                        followerCount: 0,
                        followingCount: 0,
                        pointsTotal: 0,
                        pointsActive: 0,
                        createdAt: nil,
                        settings: [:],
                        bio: nil
                    )
                )
            } label: {
                HStack(spacing: 12) {
                    detailAvatar
                    Text(displayName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(.textPrimary))
                }
            }
            .buttonStyle(.plain)

            if let postType = post.postType, postType != .listShare {
                PostTypePill(type: postType)
            }

            Spacer()

            if !timestampText.isEmpty {
                Text(timestampText)
                    .font(.system(size: 14))
                    .foregroundStyle(Color(.textTertiary))
                    .accessibilityLabel(timestampAccessibilityText)
            }

            if post.userID == authViewModel.user?.id {
                Menu {
                    Button(role: .destructive) {
                        showDeleteAlert = true
                    } label: {
                        Label("Delete Post", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16))
                        .foregroundStyle(Color(.textTertiary))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
            }
        }
    }

    @ViewBuilder
    private var detailAvatar: some View {
        if let avatarURL, let url = URL(string: avatarURL) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipShape(Circle())
                default:
                    detailInitialsCircle
                }
            }
        } else {
            detailInitialsCircle
        }
    }

    private var detailInitialsCircle: some View {
        Circle()
            .fill(PostUserRow.avatarColor(for: post.userID))
            .frame(width: 44, height: 44)
            .overlay(
                Text(profileInitial)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
            )
    }

    private func detailBookStrip(book: SupabasePostService.FeedBook) -> some View {
        HStack(spacing: 14) {
            BookCoverView(
                source: .from(urlString: book.primaryCoverURL),
                title: book.title,
                author: book.author ?? "",
                size: .medium,
                width: 64,
                maxHeight: 96,
                cornerRadius: 6,
                showShadow: true
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(book.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color(.textPrimary))
                    .lineLimit(2)

                if let author = book.author, !author.isEmpty {
                    Text(author)
                        .font(.system(size: 14))
                        .foregroundStyle(Color(.textSecondary))
                        .lineLimit(1)
                }

                if post.postType == .progressUpdate, let event = post.readingEvent {
                    HStack(spacing: 5) {
                        ProgressBarView(fraction: event.fraction, tint: Color(.accent), height: 5)
                            .padding(.trailing, 8)
                        Text("\(Int(round(event.fraction * 100)))%")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(.accent))
                    }
                    .padding(.top, 2)
                } else if post.postType == .review, let rating = post.rating {
                    HStack(spacing: 3) {
                        ForEach(1...5, id: \.self) { index in
                            detailStarImage(for: index, rating: rating)
                                .font(.system(size: 13))
                                .foregroundStyle(Color(.decorativeMustard))
                        }
                    }
                    .padding(.top, 2)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color(.backgroundSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func detailStarImage(for index: Int, rating: Double) -> Image {
        if Double(index) <= rating {
            return Image(systemName: "star.fill")
        } else if Double(index) - 0.5 <= rating {
            return Image(systemName: "star.leadinghalf.filled")
        } else {
            return Image(systemName: "star")
        }
    }

    private var detailInteractionBar: some View {
        HStack(spacing: 20) {
            Button(action: onLikeTapped) {
                HStack(spacing: 6) {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .foregroundStyle(isLiked ? Color(.decorativeRust) : Color(.textTertiary))
                    if likeCount > 0 {
                        Text("\(likeCount)")
                            .foregroundStyle(isLiked ? Color(.decorativeRust) : Color(.textTertiary))
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(likeDisabled)

            HStack(spacing: 6) {
                Image(systemName: "bubble.right")
                if (post.commentCount ?? 0) > 0 {
                    Text("\(post.commentCount ?? 0)")
                }
            }
            .foregroundStyle(Color(.textTertiary))

            Spacer()
        }
        .font(.system(size: 18))
    }

    // MARK: - Comment Composer

    private var commentComposer: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let replying = replyingTo {
                HStack(spacing: 6) {
                    Text("Replying to")
                        .font(.system(size: 13))
                        .foregroundStyle(Color(.textTertiary))
                    Text("@\(replying.profile?.username ?? "user")")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(.textSecondary))
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            replyingTo = nil
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(Color(.textTertiary))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(.backgroundSecondary))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            HStack(alignment: .bottom, spacing: 8) {
                ZStack(alignment: .leading) {
                    if commentText.isEmpty {
                        Text(replyingTo != nil ? "Write a reply..." : "Write a comment...")
                            .font(.system(size: 15))
                            .foregroundStyle(Color(.textTertiary))
                            .padding(.vertical, 8)
                    }

                    TextEditor(text: $commentText)
                        .font(.system(size: 15))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 20, maxHeight: 120)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 4)
                        .focused($isComposerFocused)
                }

                Button {
                    Task { await submitComment() }
                } label: {
                    if isSubmittingComment {
                        ProgressView()
                            .frame(width: 28, height: 28)
                    } else {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(
                                commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    ? Color(.textTertiary)
                                    : .accentColor
                            )
                    }
                }
                .buttonStyle(.plain)
                .padding(.bottom, 2)
                .disabled(isSubmittingComment || commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .padding(.vertical, 4)
            .background(Color(.backgroundSecondary))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }

    // MARK: - Comments Section

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Comments")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color(.textSecondary))
                .padding(.bottom, 4)

            if isLoadingComments {
                ProgressView()
                    .frame(maxWidth: .infinity, alignment: .center)
            } else if let commentsError {
                Text(commentsError)
                    .font(.system(size: 15))
                    .foregroundStyle(Color(.textTertiary))
            } else if commentTree.isEmpty {
                Text("No comments yet")
                    .font(.system(size: 15))
                    .foregroundStyle(Color(.textTertiary))
            } else {
                ForEach(commentTree) { node in
                    commentRow(node.comment, isReply: false)

                    ForEach(node.children) { child in
                        commentRow(child.comment, isReply: true)
                    }
                }
            }
        }
    }

    // MARK: - Comment Row

    private func commentRow(_ comment: SupabasePostService.FeedComment, isReply: Bool) -> some View {
        let isLiked = likedCommentIDs.contains(comment.id)
        let likeCount = localCommentLikeCounts[comment.id] ?? (comment.likeCount ?? 0)
        let isOwned = comment.userID == authViewModel.user?.id

        return VStack(alignment: .leading, spacing: 8) {
            if isReply, let parentID = comment.parentID {
                let parentName = parentDisplayName(for: parentID)
                HStack(spacing: 4) {
                    Image(systemName: "arrowshape.turn.up.left.fill")
                        .font(.system(size: 10))
                    Text(parentName)
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(Color(.textTertiary))
                .padding(.leading, isReply ? 44 : 0)
            }

            HStack(alignment: .top, spacing: 10) {
                NavigationLink {
                    ProfileDetailView(
                        profile: DatabaseProfile(
                            id: comment.userID,
                            username: comment.profile?.username ?? "unknown",
                            displayName: comment.profile?.displayName,
                            avatarURL: comment.profile?.avatarURL,
                            headerURL: nil,
                            isPrivate: false,
                            premiumUntil: nil,
                            followerCount: 0,
                            followingCount: 0,
                            pointsTotal: 0,
                            pointsActive: 0,
                            createdAt: nil,
                            settings: [:],
                            bio: nil
                        )
                    )
                } label: {
                    commentAvatar(for: comment, small: isReply)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        NavigationLink {
                            ProfileDetailView(
                                profile: DatabaseProfile(
                                    id: comment.userID,
                                    username: comment.profile?.username ?? "unknown",
                                    displayName: comment.profile?.displayName,
                                    avatarURL: comment.profile?.avatarURL,
                                    headerURL: nil,
                                    isPrivate: false,
                                    premiumUntil: nil,
                                    followerCount: 0,
                                    followingCount: 0,
                                    pointsTotal: 0,
                                    pointsActive: 0,
                                    createdAt: nil,
                                    settings: [:],
                                    bio: nil
                                )
                            )
                        } label: {
                            Text(commentDisplayName(for: comment))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color(.textPrimary))
                        }
                        .buttonStyle(.plain)

                        let timestamp = PostTimestamp.compact(from: comment.createdAt)
                        if !timestamp.isEmpty {
                            Text("·")
                                .foregroundStyle(Color(.textTertiary))
                            Text(timestamp)
                                .foregroundStyle(Color(.textTertiary))
                        }
                    }
                    .font(.system(size: 14))

                    Text(comment.content)
                        .font(.system(size: 16))
                        .lineSpacing(5)
                        .foregroundStyle(Color(.textPrimary))
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 18) {
                        Button { toggleCommentLike(for: comment.id) } label: {
                            HStack(spacing: 4) {
                                Image(systemName: isLiked ? "heart.fill" : "heart")
                                    .foregroundStyle(isLiked ? Color(.decorativeRust) : Color(.textTertiary))
                                if likeCount > 0 {
                                    Text("\(likeCount)")
                                        .foregroundStyle(isLiked ? Color(.decorativeRust) : Color(.textTertiary))
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(commentLikeInFlight.contains(comment.id))

                        Button { startReply(to: comment) } label: {
                            Text("Reply")
                                .foregroundStyle(Color(.textTertiary))
                        }
                        .buttonStyle(.plain)

                        if isOwned {
                            Button { requestDeleteComment(comment) } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(Color(.textTertiary))
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer()
                    }
                    .font(.system(size: 15))
                    .padding(.top, 4)
                }
            }
            .padding(.leading, isReply ? 36 : 0)
        }
        .padding(.vertical, 10)
    }

    // MARK: - Helpers

    @ViewBuilder
    private func commentAvatar(for comment: SupabasePostService.FeedComment, small: Bool) -> some View {
        let name = commentDisplayName(for: comment)
        let initial = String(name.prefix(1)).uppercased()
        let color = PostUserRow.avatarColor(for: comment.userID)
        let size: CGFloat = small ? 34 : 40
        let fontSize: CGFloat = small ? 13 : 15

        if let urlStr = comment.profile?.avatarURL, let url = URL(string: urlStr) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(Circle())
                default:
                    initialsCircle(initial: initial, color: color, size: size, fontSize: fontSize)
                }
            }
        } else {
            initialsCircle(initial: initial, color: color, size: size, fontSize: fontSize)
        }
    }

    private func initialsCircle(initial: String, color: Color, size: CGFloat, fontSize: CGFloat) -> some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay(
                Text(initial)
                    .font(.system(size: fontSize, weight: .semibold))
                    .foregroundStyle(.white)
            )
    }

    private func commentDisplayName(for comment: SupabasePostService.FeedComment) -> String {
        if let dn = comment.profile?.displayName, !dn.isEmpty { return dn }
        if let un = comment.profile?.username, !un.isEmpty { return un }
        return "Unknown User"
    }

    private func parentDisplayName(for parentID: UUID) -> String {
        if let parent = flatComments.first(where: { $0.id == parentID }) {
            return commentDisplayName(for: parent)
        }
        return "user"
    }

    // MARK: - Data

    private func loadComments() async {
        isLoadingComments = true
        commentsError = nil
        defer { isLoadingComments = false }

        do {
            let flat = try await postService.fetchComments(for: post.id)
            flatComments = flat
            commentTree = CommentNode.buildTree(from: flat)

            localCommentLikeCounts = Dictionary(
                uniqueKeysWithValues: flat.map { ($0.id, $0.likeCount ?? 0) }
            )

            if let userID = authViewModel.user?.id {
                likedCommentIDs = try await postService.fetchLikedCommentIDs(for: userID, postID: post.id)
            }
        } catch {
            commentsError = error.localizedDescription
        }
    }

    private func submitComment() async {
        let trimmed = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let userID = authViewModel.user?.id else {
            commentsError = "You must be signed in to comment."
            return
        }

        isSubmittingComment = true
        commentsError = nil
        defer { isSubmittingComment = false }

        do {
            _ = try await postService.createComment(
                postID: post.id,
                userID: userID,
                content: trimmed,
                parentID: replyingTo?.id
            )
            commentText = ""
            replyingTo = nil
            isComposerFocused = false
            await loadComments()
        } catch {
            commentsError = error.localizedDescription
        }
    }

    // MARK: - Comment Likes

    private func toggleCommentLike(for commentID: UUID) {
        guard let userID = authViewModel.user?.id else { return }
        guard !commentLikeInFlight.contains(commentID) else { return }

        commentLikeInFlight.insert(commentID)

        let wasLiked = likedCommentIDs.contains(commentID)
        let original = localCommentLikeCounts[commentID] ?? 0

        if wasLiked {
            likedCommentIDs.remove(commentID)
            localCommentLikeCounts[commentID] = max(0, original - 1)
        } else {
            likedCommentIDs.insert(commentID)
            localCommentLikeCounts[commentID] = original + 1
        }

        Task {
            do {
                if wasLiked {
                    try await postService.unlikeComment(commentID: commentID, userID: userID)
                } else {
                    try await postService.likeComment(commentID: commentID, userID: userID)
                }
            } catch {
                if wasLiked {
                    likedCommentIDs.insert(commentID)
                } else {
                    likedCommentIDs.remove(commentID)
                }
                localCommentLikeCounts[commentID] = original
            }
            commentLikeInFlight.remove(commentID)
        }
    }

    // MARK: - Reply

    private func startReply(to comment: SupabasePostService.FeedComment) {
        withAnimation(.easeInOut(duration: 0.2)) {
            replyingTo = comment
        }
        isComposerFocused = true
    }

    // MARK: - Delete Comment

    private func requestDeleteComment(_ comment: SupabasePostService.FeedComment) {
        commentToDelete = comment
        showDeleteCommentAlert = true
    }

    private func performDeleteComment(_ comment: SupabasePostService.FeedComment) async {
        do {
            try await postService.deleteComment(commentID: comment.id, postID: post.id)
            await loadComments()
        } catch {
            print("[PostDetailView] Delete comment failed: \(error)")
        }
    }

    private func countDescendants(of commentID: UUID) -> Int {
        func count(in nodes: [CommentNode]) -> Int {
            for node in nodes {
                if node.id == commentID { return node.descendantCount }
                let found = count(in: node.children)
                if found >= 0 { return found }
            }
            return -1
        }
        return max(0, count(in: commentTree))
    }
}
