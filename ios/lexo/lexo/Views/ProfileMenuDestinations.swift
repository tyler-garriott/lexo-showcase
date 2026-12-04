//
//  ProfileMenuDestinations.swift
//  lexo
//
//  The five destination views reached from ProfileMenuList. Bundled
//  into one file because each is small; if any grows past ~150 lines,
//  lift it out into its own file.
//
//  Responsibilities, in order:
//    - ProfilePostsDestination       → list of the user's posts
//    - ProfileActivityDestination    → the existing ReadingActivitySection,
//                                      wrapped. Still mock data for now.
//    - ProfileStatsDestination       → the existing ProfileStatsGrid,
//                                      wrapped. Still mock data for now.
//    - ProfileGoalsDestination       → both goals listed with inline
//                                      edit affordance (reuses GoalEditorSheet)
//    - ProfileAchievementsDestination → ContentUnavailableView placeholder
//

import SwiftUI
import Auth

// MARK: - Posts

struct ProfilePostsDestination: View {
    let userID: UUID
    @EnvironmentObject var authViewModel: AuthViewModel

    @State private var userPosts: [SupabasePostService.FeedPost] = []
    @State private var isLoading = false
    @State private var likedPostIDs: Set<UUID> = []
    @State private var localLikeCounts: [UUID: Int] = [:]
    @State private var likeInFlightPostIDs: Set<UUID> = []

    private let postService = SupabasePostService()

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if isLoading {
                    ProgressView().padding(.top, 40)
                } else if userPosts.isEmpty {
                    ContentUnavailableView(
                        "No Posts Yet",
                        systemImage: "bubble.left.and.text.bubble.right",
                        description: Text("Your posts will show up here.")
                    )
                    .padding(.top, 40)
                } else {
                    ForEach(Array(userPosts.enumerated()), id: \.element.id) { index, post in
                        PostCardView(
                            post: post,
                            isLiked: likedPostIDs.contains(post.id),
                            likeCount: localLikeCounts[post.id] ?? post.likeCount ?? 0,
                            onLikeTapped: { Task { await toggleLike(for: post) } },
                            likeDisabled: likeInFlightPostIDs.contains(post.id),
                            displayName: PostDisplayName.name(for: post),
                            profileInitial: PostDisplayName.initial(for: post),
                            timestampText: PostTimestamp.compact(from: post.createdAt),
                            timestampAccessibilityText: PostTimestamp.accessible(from: post.createdAt),
                            avatarURL: post.profile?.avatarURL,
                            postUserID: post.userID,
                            isOwned: post.userID == authViewModel.user?.id,
                            onDelete: { Task { await deletePost(post) } }
                        )
                        if index < userPosts.count - 1 { Divider() }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(Color.backgroundPrimary)
        .navigationTitle("Posts")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            userPosts = try await postService.fetchUserPosts(userID: userID)
            localLikeCounts = Dictionary(
                uniqueKeysWithValues: userPosts.map { ($0.id, $0.likeCount ?? 0) }
            )
            likedPostIDs = try await postService.fetchLikedPostIDs(for: userID)
        } catch {
            print("[ProfilePostsDestination] load failed: \(error)")
        }
    }

    private func deletePost(_ post: SupabasePostService.FeedPost) async {
        do {
            try await postService.deletePost(postID: post.id)
            userPosts.removeAll { $0.id == post.id }
            localLikeCounts.removeValue(forKey: post.id)
            likedPostIDs.remove(post.id)
        } catch { print("[ProfilePostsDestination] delete failed: \(error)") }
    }

    private func toggleLike(for post: SupabasePostService.FeedPost) async {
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
            // Revert optimistic change on failure.
            if wasLiked { likedPostIDs.insert(post.id) }
            else { likedPostIDs.remove(post.id) }
            localLikeCounts[post.id] = originalCount
        }
    }
}

// MARK: - Activity

struct ProfileActivityDestination: View {
    let userID: UUID

    @State private var logs: [ReadingLogEntry] = []
    @State private var isLoading = true

    private let progressService = ProfileProgressService()

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if isLoading {
                    ProgressView().padding(.top, 20)
                } else {
                    ReadingActivitySection(logs: logs)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .background(Color.backgroundPrimary)
        .navigationTitle("Activity")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            defer { isLoading = false }
            do {
                let dates = try await progressService.readingActivityDates(userID: userID)
                logs = dates.map { ReadingLogEntry(date: $0) }
            } catch {
                print("[ProfileActivityDestination] load failed: \(error)")
            }
        }
    }
}

// MARK: - Stats

struct ProfileStatsDestination: View {
    let userID: UUID

    @State private var stats: ProfileStats?
    @State private var isLoading = true

    private let progressService = ProfileProgressService()
    private let profileService = SupabaseProfileService()

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let stats {
                    ProfileStatsGrid(stats: stats)
                } else if isLoading {
                    ProgressView().padding(.top, 20)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .background(Color.backgroundPrimary)
        .navigationTitle("In-depth Stats")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            defer { isLoading = false }
            do {
                async let profileFetch = profileService.fetchProfile(for: userID)
                async let totalBooks = progressService.totalBooksRead(userID: userID)
                async let avgDays = progressService.averageDaysToFinish(userID: userID)
                let (profile, books, avg) = try await (profileFetch, totalBooks, avgDays)

                let iso = ISO8601DateFormatter()
                iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                let createdAt = profile.createdAt.flatMap { iso.date(from: $0) } ?? Date()

                stats = ProfileStats(
                    accountCreatedAt: createdAt,
                    booksRead: books,
                    points: profile.pointsTotal,
                    averageDaysToFinish: avg,
                    readingLogs: []
                )
            } catch {
                print("[ProfileStatsDestination] load failed: \(error)")
            }
        }
    }
}

// MARK: - Goals

struct ProfileGoalsDestination: View {
    let userID: UUID

    @State private var goals: ProfileGoals = ProfileGoals(
        dailyMinuteGoal: ProfileGoals.defaultDailyMinutes,
        yearlyBookGoal: nil,
        yearlyBookGoalYear: nil
    )
    @State private var editing: GoalKind?

    private let goalsService = ProfileGoalsService()

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                row(
                    title: "Daily Minutes",
                    value: "\(goals.dailyMinuteGoal) min",
                    icon: "clock.fill"
                ) { editing = .daily }

                row(
                    title: "Yearly Books",
                    value: goals.yearlyBookGoal.map { "\($0) books" } ?? "Not set",
                    icon: "books.vertical.fill"
                ) { editing = .yearly }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
        }
        .background(Color.backgroundPrimary)
        .navigationTitle("Reading Goals")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(item: $editing) { kind in
            GoalEditorSheet(kind: kind, goals: goals, userID: userID) { updated in
                goals = updated
            }
        }
    }

    private func load() async {
        do { goals = try await goalsService.fetchGoals(userID: userID) }
        catch { print("[ProfileGoalsDestination] load failed: \(error)") }
    }

    private func row(
        title: String,
        value: String,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.accentColor.opacity(0.15))
                    .frame(width: 32, height: 32)
                    .overlay(
                        Image(systemName: icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.primary)
                    Text(value)
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .glassEffect(in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Achievements (placeholder)

struct ProfileAchievementsDestination: View {
    var body: some View {
        ContentUnavailableView(
            "Coming Soon",
            systemImage: "trophy.fill",
            description: Text("Achievements are on their way.")
        )
        .background(Color.backgroundPrimary)
        .navigationTitle("Achievements")
        .navigationBarTitleDisplayMode(.inline)
    }
}
