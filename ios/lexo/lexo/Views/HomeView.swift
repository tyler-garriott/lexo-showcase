//
//  HomeView.swift
//  lexo
//
//  Created by Gavin Picard on 2/9/26.
//

import SwiftUI
import Foundation
import Auth

struct HomeView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    
    @State private var streak: SupabaseReadingSessionService.ReadingStreak = .empty
    @State private var activeReaders: [SupabaseReadingSessionService.ActiveReader] = []
    private let sessionService = SupabaseReadingSessionService.shared


    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // MARK: - Active Readers
                    if !activeReaders.isEmpty {
                        activeReadersSection
                    }

                    // MARK: - Reading Streak
                    readingStreakCard

                    // MARK: - Feed
                    feedSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .navigationTitle("Home")
            .toolbarTitleDisplayMode(.inlineLarge)
            .background(.backgroundPrimary)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        NotificationsView()
                    } label: {
                        Image(systemName: "bell")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .tint(.textPrimary)
                }
            }
            .task {
                await loadActiveReaders()
                await loadStreak()
            }
        }
    }

    // MARK: - Active Readers

    private var activeReadersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            //Text("Friends")
            //    .font(.system(size: 15, weight: .semibold, design: .rounded))
             //   .foregroundStyle(.secondary)
             //   .padding(.leading, 2)

            ActiveReadersRow(
                readers: activeReaders,
                currentUserID: authViewModel.user?.id
            )
            .padding(.horizontal, -16)
        }
    }

    private func loadStreak() async {
        guard let userID = authViewModel.user?.id else { return }
        do {
            streak = try await sessionService.fetchReadingStreak(userID: userID)
        } catch {
            print("[HomeView] Failed to load streak: \(error)")
        }
    }

    private func loadActiveReaders() async {
        guard let userID = authViewModel.user?.id else { return }
        do {
            let active = try await sessionService.fetchActiveReaders(currentUserID: userID)
            let activeUserIDs = active.map(\.userID)
            let recent = try await sessionService.fetchRecentReaders(
                currentUserID: userID,
                excludingUserIDs: activeUserIDs
            )

            var all = active + recent

            let currentUserAlreadyIncluded = all.contains { $0.userID == userID }
            if !currentUserAlreadyIncluded,
               let lastSession = try await sessionService.fetchCurrentUserLastSession(userID: userID) {
                all.append(lastSession)
            }

            withAnimation(.easeInOut(duration: 0.3)) {
                activeReaders = all
            }
        } catch {
            print("[HomeView] Failed to load active readers: \(error)")
        }
    }

    // MARK: - Reading Streak Card

    private var readingStreakCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.system(size: 28))
                .foregroundStyle(streak.count > 0 ? Color.orange : Color.gray.opacity(0.4))

            VStack(alignment: .leading, spacing: 2) {
                Text(streak.count == 0 ? "No streak yet" : "\(streak.count)-day streak")
                    .font(.custom("AveriaSerifLibre-Bold", size: 17))

                Text(streakSubtitle)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            // Last 7 days dots (left = today, right = 6 days ago)
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { index in
                    Circle()
                        .fill(streak.lastSevenDays[6 - index] ? Color.orange : Color.gray.opacity(0.25))
                        .frame(width: 8, height: 8)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.backgroundSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var streakSubtitle: String {
        if streak.readToday {
            return streak.count == 1 ? "You started a streak today!" : "Great job — you've read \(streak.count) days in a row!"
        } else if streak.count > 0 {
            return "Read today to extend your \(streak.count)-day streak!"
        } else {
            return "Read today to start a streak."
        }
    }

    // MARK: - Feed Section

    private var feedSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            //Text("Feed")
             //   .font(.system(size: 20, weight: .bold, design: .rounded))
              //  .padding(.top, 4)

            FeedView()
        }
    }
    
    // MARK: - Book Promo Card (placeholder)

    private var bookPromoCard: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color.gray.opacity(0.25))
                .frame(width: 50, height: 72)
                .overlay(
                    Image(systemName: "book.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text("Promoted")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                Text("Discover a New Read")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))

                Text("Author Name")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(12)
        .background(Color(.backgroundSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

}

#Preview {
    HomeView()
}
