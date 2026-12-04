//
//  UnifiedProfileHeader.swift
//  lexo
//
//  Shared header used by both ProfileView (own) and ProfileDetailView (other).
//  Shows avatar, name, bio, follower stats, and context-specific actions.
//

import SwiftUI

struct UnifiedProfileHeader: View {
    let profile: DatabaseProfile
    let isOwnProfile: Bool
    @Binding var isFollowing: Bool
    var booksReadCount: Int = 0

    // Callbacks
    var onFollowTapped: (() -> Void)? = nil
    var onEditTapped: (() -> Void)? = nil
    var onSettingsTapped: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            // MARK: - Avatar
            avatar

            // MARK: - Name stack
            VStack(spacing: 2) {
                Text(profile.displayName ?? profile.username)
                    .font(.custom("AveriaSerifLibre-Bold", size: 24))
                    .foregroundStyle(Color(.textPrimary))
                    .lineLimit(1)

                Text("@\(profile.username)")
                    .font(.system(size: 15, design: .rounded))
                    .foregroundStyle(Color(.textSecondary))
                    .lineLimit(1)
            }

            // MARK: - Bio
            if let bio = profile.bio, !bio.isEmpty {
                Text(bio)
                    .font(.system(size: 14, design: .rounded))
                    .foregroundStyle(Color(.textPrimary))
                    .lineLimit(3)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // MARK: - Followers / Following
            HStack(spacing: 6) {
                HStack(spacing: 3) {
                    Text("\(profile.followerCount)")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(.textPrimary))
                    Text(profile.followerCount == 1 ? "follower" : "followers")
                        .font(.system(size: 15, design: .rounded))
                        .foregroundStyle(Color(.textTertiary))
                }

                Text("·")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(.textTertiary))

                HStack(spacing: 3) {
                    Text("\(profile.followingCount)")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(.textPrimary))
                    Text("following")
                        .font(.system(size: 15, design: .rounded))
                        .foregroundStyle(Color(.textTertiary))
                }
            }

            // MARK: - Follow Button
            if !isOwnProfile {
                followButton
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 0)
        .padding(.bottom, 8)
    }

    // MARK: - Avatar

    @ViewBuilder
    private var avatar: some View {
        let size: CGFloat = 80

        if let urlString = profile.avatarURL, let url = URL(string: urlString) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    avatarPlaceholder
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
        } else {
            avatarPlaceholder
                .frame(width: size, height: size)
        }
    }

    private var avatarPlaceholder: some View {
        Circle()
            .fill(Color(red: 0.6, green: 0.5, blue: 0.8))
            .overlay(
                Text(profile.username.prefix(1).uppercased())
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white)
            )
    }

    // MARK: - Follow Button

    @ViewBuilder
    private var followButton: some View {
        Button {
            onFollowTapped?()
        } label: {
            Text(isFollowing ? "Following" : "Follow")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(isFollowing ? Color(.textTertiary) : Color(.textPrimary))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(isFollowing ? Color(.backgroundSecondary) : Color(.accent))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
