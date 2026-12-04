//
//  ProfileView.swift
//  lexo
//
//  The user's own profile screen.
//  Uses UnifiedProfileHeader + 3 underline tabs:
//    1. Overview  — daily + yearly progress cards, quick links
//    2. Posts     — user's post feed (inline)
//    3. Stats     — stat grid, reading activity chart, achievements link
//
//  Destination views live in ProfileMenuDestinations.swift.
//  Service layer lives in ProfileServices.swift.
//

import SwiftUI
import Supabase

// MARK: - ProfileView

struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel

    @State private var profile: DatabaseProfile?
    @State private var isLoadingProfile = true
    @State private var errorText: String?
    @State private var showEditProfile = false
    @State private var isFollowing = false
    @State private var hasRunRollover = false
    @State private var postCount: Int?
    @State private var showSettings = false
    @State private var booksReadCount: Int = 0
    @State private var selectedTab: OwnProfileTab = .overview

    @State private var navigationPath = NavigationPath()
    @State private var toolbarOpacity: Double = 1

    private let profileService = SupabaseProfileService()
    private let goalsService = ProfileGoalsService()
    private let rolloverService = YearlyGoalRolloverService()
    private let postService = SupabasePostService()
    private let progressService = ProfileProgressService()

    var body: some View {
        NavigationStack(path: $navigationPath) {
            Group {
                if isLoadingProfile {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let profile {
                    ScrollView {
                        VStack(spacing: 20) {
                            UnifiedProfileHeader(
                                profile: profile,
                                isOwnProfile: true,
                                isFollowing: $isFollowing,
                                booksReadCount: booksReadCount
                            )

                            UnderlineTabPicker(selection: $selectedTab)

                            // Tab content
                            if let userID = authViewModel.user?.id {
                                Group {
                                    switch selectedTab {
                                    case .overview:
                                        OwnProfileOverviewTab(userID: userID, navigationPath: $navigationPath)
                                    case .posts:
                                        OwnProfilePostsTab(userID: userID)
                                    case .stats:
                                        OwnProfileStatsTab(userID: userID, profile: profile, navigationPath: $navigationPath)
                                    }
                                }
                            }
                        }
                        .padding(.top, 8)
                        .padding(.bottom, 32)
                    }
                    .onScrollGeometryChange(for: Bool.self) { geo in
                        let scrolled = geo.contentOffset.y + geo.contentInsets.top
                        return scrolled < 10
                    } action: { _, nearTop in
                        let target: Double = nearTop ? 1 : 0
                        if target != toolbarOpacity {
                            withAnimation(.easeInOut(duration: 0.1)) {
                                toolbarOpacity = target
                            }
                        }
                    }
                    .refreshable {
                        await loadProfile()
                        await loadPostCount()
                        await loadBooksReadCount()
                    }
                    .sheet(isPresented: $showEditProfile) {
                        EditProfileView(profile: profile) {
                            await loadProfile()
                        }
                    }
                } else {
                    ContentUnavailableView(
                        "Profile Not Found",
                        systemImage: "person.crop.circle.badge.exclamationmark",
                        description: Text(errorText ?? "Could not load your profile.")
                    )
                }
            }
            .background(.backgroundPrimary)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top) {
                customNavigationBar
            }
            .navigationDestination(isPresented: $showSettings) {
                SettingsView()
            }
            .task {
                await loadProfile()
                await runRolloverIfNeeded()
                await loadPostCount()
                await loadBooksReadCount()
            }
            .navigationDestination(for: ProfileMenuDestination.self) { dest in
                switch dest {
                case .posts:
                    if let userID = authViewModel.user?.id {
                        ProfilePostsDestination(userID: userID)
                    }
                case .activity:
                    if let userID = authViewModel.user?.id {
                        ProfileActivityDestination(userID: userID)
                    }
                case .stats:
                    if let userID = authViewModel.user?.id {
                        ProfileStatsDestination(userID: userID)
                    }
                case .goals:
                    if let userID = authViewModel.user?.id {
                        ProfileGoalsDestination(userID: userID)
                    }
                case .achievements:
                    ProfileAchievementsDestination()
                }
            }
        }
    }

    // MARK: - Custom Navigation Bar

    private var customNavigationBar: some View {
        HStack {
            Spacer()

            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 12) {
                    Button {
                        showEditProfile = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 24, weight: .medium))
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular.interactive(), in: .circle)
                            .tint(.textPrimary)
                    }

                    Menu {
                        Button {
                            showSettings = true
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }

                        Divider()

                        Button(role: .destructive) {
                            Task { await authViewModel.signOut() }
                        } label: {
                            Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 20, weight: .medium))
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular.interactive(), in: .circle)
                            .tint(.textPrimary)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .blur(radius: (1 - toolbarOpacity) * 10)
        .opacity(toolbarOpacity)
        .allowsHitTesting(toolbarOpacity > 0)
    }

    // MARK: - Loaders

    private func loadProfile() async {
        guard let userID = authViewModel.user?.id else {
            errorText = "No user ID"
            isLoadingProfile = false
            return
        }
        do {
            profile = try await profileService.fetchProfile(for: userID)
        } catch {
            errorText = error.localizedDescription
            if profile == nil { isLoadingProfile = false }
        }
        isLoadingProfile = false
    }

    private func loadPostCount() async {
        guard let userID = authViewModel.user?.id else { return }
        do {
            let posts = try await postService.fetchUserPosts(userID: userID)
            postCount = posts.count
        } catch {
            print("[ProfileView] loadPostCount failed: \(error)")
        }
    }

    private func loadBooksReadCount() async {
        guard let userID = authViewModel.user?.id else { return }
        do {
            booksReadCount = try await progressService.booksReadThisYear(userID: userID)
        } catch {
            print("[ProfileView] loadBooksReadCount failed: \(error)")
        }
    }

    private func runRolloverIfNeeded() async {
        guard !hasRunRollover else { return }
        guard let userID = authViewModel.user?.id else { return }

        do {
            let goals = try await goalsService.fetchGoals(userID: userID)
            try await rolloverService.performRolloverIfNeeded(goals: goals, userID: userID)
            hasRunRollover = true
        } catch {
            print("[ProfileView] rollover failed: \(error)")
        }
    }
}

// MARK: - Overview Tab (Own Profile)

private struct OwnProfileOverviewTab: View {
    let userID: UUID
    @Binding var navigationPath: NavigationPath

    @Environment(ReadingSessionManager.self) private var session

    @State private var goals: ProfileGoals = ProfileGoals(
        dailyMinuteGoal: ProfileGoals.defaultDailyMinutes,
        yearlyBookGoal: nil,
        yearlyBookGoalYear: nil
    )
    @State private var minutesToday: Double = 0
    @State private var booksThisYear: Int = 0
    @State private var booksThisYearDetails: [DatabaseShelfBook] = []
    @State private var isLoading = true
    @State private var now: Date = Date()
    @State private var editing: GoalKind?
    @State private var streak: SupabaseReadingSessionService.ReadingStreak = .empty
    @State private var calendarMonth: Date = Date()
    @State private var calendarData: [Int: ProfileProgressService.DayBookInfo] = [:]

    private let progressService = ProfileProgressService()
    private let goalsService = ProfileGoalsService()
    private let sessionService = SupabaseReadingSessionService.shared

    var body: some View {
        VStack(spacing: 16) {
            todayCard
            thisYearCard

            readingCalendarCard
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .task(id: userID) { await loadAll() }
        .onChange(of: session.isActive) { _, _ in
            Task { await loadProgress() }
        }
        .sheet(item: $editing) { kind in
            GoalEditorSheet(
                kind: kind,
                goals: goals,
                userID: userID
            ) { updated in
                goals = updated
            }
        }
    }

    // MARK: Today Card

    private var todayCard: some View {
        Button {
            editing = .daily
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Text("Today")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Color(.textTertiary))

                HStack {
                    Text("\(Int(displayedMinutes)) of \(goals.dailyMinuteGoal) min")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(.textPrimary))

                    Spacer(minLength: 0)

                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(streak.count > 0 ? Color.orange : Color.gray.opacity(0.4))
                        Text("\(streak.count)")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(streak.count > 0 ? Color.orange : Color(.textTertiary))
                    }
                }

                ProgressBarView(fraction: dailyProgress, tint: .accent, height: 6)
                    .frame(height: 6)
            }
            .padding(14)
            .background(Color(.backgroundSecondary))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .task(id: session.isActive) {
            guard session.isActive else { return }
            while !Task.isCancelled && session.isActive {
                try? await Task.sleep(for: .seconds(1))
                now = Date()
            }
        }
    }

    private var displayedMinutes: Double {
        var total = minutesToday
        if session.isActive {
            let liveSeconds = session.accumulatedDuration +
                (session.currentSegmentStart.map { segStart in
                    session.isPaused ? 0 : now.timeIntervalSince(segStart)
                } ?? 0)
            total += liveSeconds / 60.0
        }
        return total
    }

    private var dailyProgress: Double {
        guard goals.dailyMinuteGoal > 0 else { return 0 }
        return displayedMinutes / Double(goals.dailyMinuteGoal)
    }

    // MARK: This Year Card

    private var thisYearCard: some View {
        Button {
            editing = .yearly
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Text("This Year")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Color(.textTertiary))

                if let goal = goals.yearlyBookGoal {
                    Text("\(booksThisYear) of \(goal) books")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(.textPrimary))
                } else {
                    Text("Tap to set a goal")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(.textPrimary))
                }

                if goals.yearlyBookGoal != nil {
                    ProgressBarView(fraction: yearlyProgress, tint: .accent, height: 6)
                        .frame(height: 6)
                }

                if !booksThisYearDetails.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(booksThisYearDetails) { shelfBook in
                                BookCoverView(
                                    source: CoverSource.from(urlString: shelfBook.books.primaryCoverURL),
                                    title: shelfBook.books.title,
                                    author: shelfBook.books.author ?? "",
                                    size: .medium,
                                    width: 56,
                                    showOverlay: true,
                                    cornerRadius: 4,
                                    showShadow: false
                                )
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                    .allowsHitTesting(true)
                }
            }
            .padding(14)
            .background(Color(.backgroundSecondary))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var yearlyProgress: Double {
        guard let goal = goals.yearlyBookGoal, goal > 0 else { return 0 }
        return Double(booksThisYear) / Double(goal)
    }

    // MARK: Reading Calendar

    private var readingCalendarCard: some View {
        VStack(spacing: 10) {
            HStack {
                Button {
                    changeMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(.textTertiary))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }

                Spacer()

                Text(monthYearString(from: calendarMonth))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(.textPrimary))

                Spacer()

                Button {
                    changeMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(.textTertiary))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
            }

            let weekdaySymbols = Calendar.current.veryShortWeekdaySymbols
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(.textTertiary))
                        .frame(maxWidth: .infinity)
                }

                ForEach(0..<startingWeekday, id: \.self) { _ in
                    Color.clear
                        .aspectRatio(2 / 3, contentMode: .fit)
                }

                ForEach(1...daysInMonth, id: \.self) { day in
                    calendarDayCell(day: day)
                }
            }
        }
        .padding(14)
        .background(Color(.backgroundSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .task(id: calendarMonth) {
            await loadCalendarData()
        }
    }

    @ViewBuilder
    private func calendarDayCell(day: Int) -> some View {
        let today = isCurrentDay(day)

        if let bookInfo = calendarData[day] {
            BookCoverView(
                source: CoverSource.from(urlString: bookInfo.primaryCoverURL),
                title: bookInfo.title,
                author: bookInfo.author ?? "",
                size: .small,
                width: 28,
                showOverlay: false,
                cornerRadius: 3,
                showShadow: false
            )
            .frame(maxWidth: .infinity)
        } else {
            Text("\(day)")
                .font(.system(size: 13, weight: today ? .bold : .regular, design: .rounded))
                .foregroundStyle(today ? Color.accentColor : Color(.textSecondary))
                .frame(maxWidth: .infinity)
                .frame(height: 42)
        }
    }

    private var startingWeekday: Int {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month], from: calendarMonth)
        guard let firstOfMonth = calendar.date(from: components) else { return 0 }
        let weekday = calendar.component(.weekday, from: firstOfMonth)
        return (weekday - calendar.firstWeekday + 7) % 7
    }

    private var daysInMonth: Int {
        Calendar.current.range(of: .day, in: .month, for: calendarMonth)?.count ?? 30
    }

    private func monthYearString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: date)
    }

    private func changeMonth(by value: Int) {
        if let newDate = Calendar.current.date(byAdding: .month, value: value, to: calendarMonth) {
            withAnimation(.easeInOut(duration: 0.2)) {
                calendarMonth = newDate
                calendarData = [:]
            }
        }
    }

    private func isCurrentDay(_ day: Int) -> Bool {
        let calendar = Calendar.current
        let now = Date()
        return calendar.component(.year, from: calendarMonth) == calendar.component(.year, from: now)
            && calendar.component(.month, from: calendarMonth) == calendar.component(.month, from: now)
            && day == calendar.component(.day, from: now)
    }

    private func loadCalendarData() async {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: calendarMonth)
        let month = calendar.component(.month, from: calendarMonth)
        do {
            calendarData = try await progressService.readingActivityForMonth(
                userID: userID,
                year: year,
                month: month
            )
        } catch {
            print("[OwnProfileOverviewTab] loadCalendarData failed: \(error)")
        }
    }

    // MARK: Loading

    private func loadAll() async {
        isLoading = true
        defer { isLoading = false }
        await loadGoals()
        await loadProgress()
        await loadStreak()
        await loadCalendarData()
    }

    private func loadStreak() async {
        do {
            streak = try await sessionService.fetchReadingStreak(userID: userID)
        } catch {
            print("[OwnProfileOverviewTab] loadStreak failed: \(error)")
        }
    }

    private func loadGoals() async {
        do { goals = try await goalsService.fetchGoals(userID: userID) }
        catch { print("[OwnProfileOverviewTab] loadGoals failed: \(error)") }
    }

    private func loadProgress() async {
        async let minutes = progressService.minutesReadToday(userID: userID)
        async let books = progressService.booksReadThisYear(userID: userID)
        async let bookDetails = progressService.booksReadThisYearWithDetails(userID: userID)
        do {
            minutesToday = try await minutes
            booksThisYear = try await books
            booksThisYearDetails = try await bookDetails
        } catch {
            print("[OwnProfileOverviewTab] loadProgress failed: \(error)")
        }
    }
}

// MARK: - Posts Tab (Own Profile)

private struct OwnProfilePostsTab: View {
    let userID: UUID
    @EnvironmentObject var authViewModel: AuthViewModel

    @State private var userPosts: [SupabasePostService.FeedPost] = []
    @State private var isLoading = false
    @State private var likedPostIDs: Set<UUID> = []
    @State private var localLikeCounts: [UUID: Int] = [:]
    @State private var likeInFlightPostIDs: Set<UUID> = []
    @State private var selectedPost: SupabasePostService.FeedPost?

    private let postService = SupabasePostService()

    var body: some View {
        LazyVStack(spacing: 12) {
            if isLoading {
                ProgressView().padding(.top, 20)
            } else if userPosts.isEmpty {
                ContentUnavailableView(
                    "No Posts Yet",
                    systemImage: "bubble.left.and.text.bubble.right",
                    description: Text("Your posts will show up here.")
                )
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
                    }
                    .buttonStyle(.plain)
                    if post.id != userPosts.last?.id { Divider() }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 32)
        .task { await load() }
        .navigationDestination(item: $selectedPost) { post in
            PostDetailView(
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
                onDelete: { Task { await deletePost(post) } }
            )
        }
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
            print("[OwnProfilePostsTab] load failed: \(error)")
        }
    }

    private func deletePost(_ post: SupabasePostService.FeedPost) async {
        do {
            try await postService.deletePost(postID: post.id)
            withAnimation {
                userPosts.removeAll { $0.id == post.id }
                localLikeCounts.removeValue(forKey: post.id)
                likedPostIDs.remove(post.id)
            }
        } catch {
            print("[OwnProfilePostsTab] delete failed: \(error)")
        }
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
            if wasLiked { likedPostIDs.insert(post.id) }
            else { likedPostIDs.remove(post.id) }
            localLikeCounts[post.id] = originalCount
        }
    }
}

// MARK: - Stats Tab (Own Profile)

private struct OwnProfileStatsTab: View {
    let userID: UUID
    let profile: DatabaseProfile
    @Binding var navigationPath: NavigationPath

    @State private var stats: ProfileStats?
    @State private var isLoading = true

    private let progressService = ProfileProgressService()

    var body: some View {
        VStack(spacing: 16) {
            if let stats {
                ProfileStatsGrid(stats: stats)
                ReadingActivitySection(logs: stats.readingLogs)
            } else if isLoading {
                ProgressView().padding(.top, 20)
            }

            // Achievements link
            Button {
                navigationPath.append(ProfileMenuDestination.achievements)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.accent)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Achievements")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(.textPrimary))
                        Text("Coming soon")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(Color(.textSecondary))
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(.textTertiary))
                }
                .padding(14)
                .background(Color(.backgroundSecondary))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 32)
        .task(id: userID) { await loadStats() }
    }

    private func loadStats() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let totalBooks = progressService.totalBooksRead(userID: userID)
            async let avgDays = progressService.averageDaysToFinish(userID: userID)
            async let activityDates = progressService.readingActivityDates(userID: userID)
            let (books, avg, dates) = try await (totalBooks, avgDays, activityDates)

            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let createdAt = profile.createdAt.flatMap { iso.date(from: $0) } ?? Date()

            stats = ProfileStats(
                accountCreatedAt: createdAt,
                booksRead: books,
                points: profile.pointsTotal,
                averageDaysToFinish: avg,
                readingLogs: dates.map { ReadingLogEntry(date: $0) }
            )
        } catch {
            print("[OwnProfileStatsTab] loadStats failed: \(error)")
        }
    }
}

// MARK: - Menu Destination Enum

enum ProfileMenuDestination: Hashable {
    case posts
    case activity
    case stats
    case goals
    case achievements
}

// MARK: - Preview

#Preview {
    ProfileView()
        .environmentObject(AuthViewModel())
}
