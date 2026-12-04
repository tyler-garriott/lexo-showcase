//
//  PostCardView.swift
//  lexo
//
//  Created by Tyler Garriott on 4/6/26.
//

import SwiftUI

// MARK: - PostCardView

struct PostCardView: View {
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
    let postUserID: UUID
    var isOwned: Bool = false
    var onDelete: (() -> Void)?

    @State private var isExpanded = false
    @State private var showDeleteAlert = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 1. User row
            PostUserRow(
                displayName: displayName,
                profileInitial: profileInitial,
                avatarURL: avatarURL,
                postUserID: postUserID,
                postType: post.postType,
                timestampText: timestampText,
                timestampAccessibilityText: timestampAccessibilityText,
                isOwned: isOwned,
                onDeleteTapped: { showDeleteAlert = true }
            )

            // 2. Book strip
            if let book = post.book {
                BookStripView(
                    book: book,
                    postType: post.postType,
                    readingEvent: post.readingEvent,
                    rating: post.rating,
                )
            }

            // 3. Post body
            if let content = post.content, !content.isEmpty {
                PostBodyView(content: content, isExpanded: $isExpanded)
            }

            // 4. Interaction bar
            PostInteractionBar(
                isLiked: isLiked,
                likeCount: likeCount,
                commentCount: post.commentCount ?? 0,
                onLikeTapped: onLikeTapped,
                likeDisabled: likeDisabled
            )
        }
        .padding(.vertical, 12)
        .alert("Delete post?", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) { onDelete?() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This post will be permanently removed.")
        }
    }
}

// MARK: - PostUserRow

struct PostUserRow: View {
    let displayName: String
    let profileInitial: String
    let avatarURL: String?
    let postUserID: UUID
    let postType: PostType?
    let timestampText: String
    let timestampAccessibilityText: String
    var isOwned: Bool = false
    var onDeleteTapped: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            NavigationLink {
                ProfileDetailView(
                    profile: DatabaseProfile(
                        id: postUserID,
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
                HStack(spacing: 10) {
                    avatarView
                    Text(displayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(.textPrimary))
                }
            }
            .buttonStyle(.plain)

            if let postType, postType != .listShare {
                PostTypePill(type: postType)
            }

            Spacer()

            if !timestampText.isEmpty {
                Text(timestampText)
                    .font(.system(size: 12))
                    .foregroundStyle(Color(.textTertiary))
                    .accessibilityLabel(timestampAccessibilityText)
            }

            if isOwned {
                Menu {
                    Button(role: .destructive) {
                        onDeleteTapped?()
                    } label: {
                        Label("Delete Post", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14))
                        .foregroundStyle(Color(.textTertiary))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
            }
        }
    }

    @ViewBuilder
    private var avatarView: some View {
        if let avatarURL, let url = URL(string: avatarURL) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                        .frame(width: 36, height: 36)
                        .clipShape(Circle())
                default:
                    initialsCircle
                }
            }
        } else {
            initialsCircle
        }
    }

    private var initialsCircle: some View {
        Circle()
            .fill(avatarColor)
            .frame(width: 36, height: 36)
            .overlay(
                Text(profileInitial)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
            )
    }

    static func avatarColor(for userID: UUID) -> Color {
        let colors: [Color] = [
            Color(.decorativeRust),
            Color(.decorativeTeal),
            Color(.decorativePlum),
            Color(.decorativeDenim),
            Color(.decorativeOlive),
            Color(.decorativeTerracotta)
        ]
        return colors[abs(userID.hashValue) % colors.count]
    }

    private var avatarColor: Color {
        Self.avatarColor(for: postUserID)
    }
}

// MARK: - PostTypePill

struct PostTypePill: View {
    let type: PostType

    var body: some View {
        Label(type.label, systemImage: type.iconName)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(backgroundColor)
            .clipShape(Capsule())
    }

    private var backgroundColor: Color {
        switch type {
        case .progressUpdate: return Color(.accent).opacity(0.12)
        case .review:         return Color(.decorativeDenim).opacity(0.12)
        case .startedReading: return Color(.decorativeTeal).opacity(0.12)
        case .finishedReading: return Color(.decorativeMustard).opacity(0.12)
        case .listShare:      return Color(.textTertiary).opacity(0.12)
        }
    }

    private var foregroundColor: Color {
        switch type {
        case .progressUpdate: return Color(.accent)
        case .review:         return Color(.decorativeDenim)
        case .startedReading: return Color(.decorativeTeal)
        case .finishedReading: return Color(.decorativeMustard)
        case .listShare:      return Color(.textTertiary)
        }
    }
}

// MARK: - BookStripView

struct BookStripView: View {
    let book: SupabasePostService.FeedBook
    let postType: PostType?
    let readingEvent: SupabasePostService.FeedReadingEvent?
    let rating: Double?
    
    /*init(strip_size: Double = 1) {
        self.strip_size = strip_size
    }*/

    var body: some View {
        HStack(spacing: 12) {
            BookCoverView(
                source: .from(urlString: book.primaryCoverURL),
                title: book.title,
                author: book.author ?? "",
                size: .medium,
                width: 50,
                maxHeight: 75,
                cornerRadius: 4,
                showShadow: true
            )

            VStack(alignment: .leading, spacing: 5) {
                Text(book.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(.textPrimary))
                    .lineLimit(2)

                if let author = book.author, !author.isEmpty {
                    Text(author)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(.textSecondary))
                        .lineLimit(1)
                }

                if postType == .progressUpdate, let event = readingEvent {
                    ProgressRow(fraction: event.fraction)
                        .padding(.top, 2)
                } else if postType == .review, let rating {
                    StarRatingRow(rating: rating)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color(.backgroundSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - ProgressRow (inside BookStrip)

private struct ProgressRow: View {
    let fraction: Double

    var body: some View {
        HStack(spacing: 5) {
            ProgressBarView(fraction: fraction, tint: Color(.accent), height: 4)
                .padding(.trailing, 8)

            Text("\(Int(round(fraction * 100)))%")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color(.accent))
        }
    }
}

// MARK: - ProgressBarView

struct ProgressBarView: View {
    let fraction: Double
    var tint: Color = Color(.accent)
    var height: CGFloat = 3

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height / 2)
                    .fill(Color(.borderSubtle))
                    .frame(height: height)

                RoundedRectangle(cornerRadius: height / 2)
                    .fill(tint)
                    .frame(width: max(0, geo.size.width * min(max(fraction, 0), 1)), height: height)
            }
        }
        .frame(height: height)
    }
}

// MARK: - StarRatingRow

private struct StarRatingRow: View {
    let rating: Double

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { index in
                starImage(for: index)
                    .font(.system(size: 10))
                    .foregroundStyle(Color(.decorativeMustard))
            }
        }
    }

    private func starImage(for index: Int) -> Image {
        let value = rating
        if Double(index) <= value {
            return Image(systemName: "star.fill")
        } else if Double(index) - 0.5 <= value {
            return Image(systemName: "star.leadinghalf.filled")
        } else {
            return Image(systemName: "star")
        }
    }
}

// MARK: - PostBodyView

private struct PostBodyView: View {
    let content: String
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(content)
                .font(.system(size: 14))
                .lineSpacing(5)
                .foregroundStyle(Color(.textPrimary))
                .lineLimit(isExpanded ? nil : 3)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !isExpanded && content.count > 120 {
                Button("Read more") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded = true
                    }
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color(.accent))
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - PostInteractionBar

struct PostInteractionBar: View {
    let isLiked: Bool
    let likeCount: Int
    let commentCount: Int
    let onLikeTapped: () -> Void
    let likeDisabled: Bool

    var body: some View {
        HStack(spacing: 16) {
            Button(action: onLikeTapped) {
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
            .disabled(likeDisabled)

            HStack(spacing: 4) {
                Image(systemName: "bubble.right")
                if commentCount > 0 {
                    Text("\(commentCount)")
                }
            }
            .foregroundStyle(Color(.textTertiary))

            Spacer()
        }
        .font(.system(size: 14))
    }
}

