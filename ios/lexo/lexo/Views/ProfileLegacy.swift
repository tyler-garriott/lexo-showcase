//
//  ProfileLegacy.swift
//  lexo
//
//  Shared types used by both ProfileView and ProfileDetailView.
//
//    - ProfileStats / ReadingLogEntry    models
//    - OwnProfileTab / OtherProfileTab   tab enums
//    - ProfileDestination                navigation enum
//    - ProfileStatsGrid / StatCard        stat cards with Liquid Glass
//    - ReadingActivitySection             chart
//    - ProfileBookGrid                    book grid (other user)
//

import SwiftUI
import Charts

// MARK: - Stats model

struct ProfileStats {
    let accountCreatedAt: Date
    let booksRead: Int
    let points: Int
    let averageDaysToFinish: Double
    let readingLogs: [ReadingLogEntry]
}

struct ReadingLogEntry: Identifiable {
    let id = UUID()
    let date: Date
}

enum ReadingActivityFilter: String, CaseIterable {
    case year = "Year"
    case month = "Month"
    case day = "Day"
}

struct ReadingActivityRow: Identifiable {
    let id = UUID()
    let label: String
    let count: Int
}

// MARK: - Tab Enums

/// Tabs for the user's own profile (ProfileView).
enum OwnProfileTab: String, CaseIterable {
    case overview = "Overview"
    case posts = "Posts"
    case stats = "Stats"
}

/// Tabs for viewing another user's profile (ProfileDetailView).
enum OtherProfileTab: String, CaseIterable {
    case overview = "Overview"
    case posts = "Posts"
    case books = "Books"
}

/// Legacy navigation destination used by ProfileDetailView.
enum ProfileDestination: Hashable {
    case post(UUID)
    case book(OpenLibraryBook)
}

// MARK: - Stats grid

struct ProfileStatsGrid: View {
    let stats: ProfileStats

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Reading Stats")
                .font(.custom("AveriaSerifLibre-Bold", size: 16))
                .foregroundStyle(Color.primary)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 12
            ) {
                StatCard(title: "Account Age", value: accountAgeText(from: stats.accountCreatedAt))
                StatCard(title: "Books Read", value: "\(stats.booksRead)")
                StatCard(title: "Points", value: "\(stats.points)")
                StatCard(title: "Avg Finish", value: String(format: "%.1f days", stats.averageDaysToFinish))
            }
        }
    }

    private func accountAgeText(from date: Date) -> String {
        let components = Calendar.current.dateComponents(
            [.year, .month, .day], from: date, to: Date()
        )
        if let years = components.year, years > 0 {
            return "\(years)y"
        } else if let months = components.month, months > 0 {
            return "\(months)mo"
        } else {
            return "\(components.day ?? 0)d"
        }
    }
}

struct StatCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value)
                .font(.custom("AveriaSerifLibre-Bold", size: 20))
                .foregroundStyle(Color.primary)
            Text(title)
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(.backgroundSecondary))
        )
    }
}

// MARK: - Reading activity section

struct ReadingActivitySection: View {
    let logs: [ReadingLogEntry]
    @State private var selectedFilter: ReadingActivityFilter = .month

    var groupedLogs: [ReadingActivityRow] {
        switch selectedFilter {
        case .year:
            let grouped = Dictionary(grouping: logs) {
                String(Calendar.current.component(.year, from: $0.date))
            }
            return grouped
                .map { ReadingActivityRow(label: $0.key, count: $0.value.count) }
                .sorted { $0.label < $1.label }
        case .month:
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM yyyy"
            let grouped = Dictionary(grouping: logs) {
                formatter.string(from: $0.date)
            }
            return grouped
                .map { ReadingActivityRow(label: $0.key, count: $0.value.count) }
                .sorted { $0.label < $1.label }
        case .day:
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM d"
            let grouped = Dictionary(grouping: logs) {
                formatter.string(from: $0.date)
            }
            return grouped
                .map { ReadingActivityRow(label: $0.key, count: $0.value.count) }
                .sorted { $0.label < $1.label }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Reading Activity")
                .font(.custom("AveriaSerifLibre-Bold", size: 18))

            Picker("Activity Filter", selection: $selectedFilter) {
                ForEach(ReadingActivityFilter.allCases, id: \.self) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
            .pickerStyle(.segmented)

            if groupedLogs.isEmpty {
                ContentUnavailableView(
                    "No Reading Activity",
                    systemImage: "chart.bar",
                    description: Text("Your reading log will appear here.")
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .glassEffect(in: .rect(cornerRadius: 16))
            } else {
                Chart(groupedLogs) { item in
                    BarMark(
                        x: .value("Period", item.label),
                        y: .value("Logs", item.count)
                    )
                    .cornerRadius(6)
                }
                .allowsHitTesting(false)
                .frame(height: 220)
                .padding(.horizontal, 8)
                .padding(.vertical, 12)
                .glassEffect(in: .rect(cornerRadius: 16))
                .chartYAxis { AxisMarks(position: .leading) }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisGridLine(); AxisTick(); AxisValueLabel()
                    }
                }
            }
        }
    }
}

// MARK: - Book grid (used by ProfileDetailView)

struct ProfileBookGrid: View {
    let books: [DatabaseShelfBook]
    let isLoading: Bool
    let emptyMessage: String
    var onBookTapped: ((OpenLibraryBook) -> Void)? = nil

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

    var body: some View {
        if isLoading {
            ProgressView().padding(.top, 20)
        } else if books.isEmpty {
            Text(emptyMessage)
                .font(.system(size: 14, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.top, 20)
        } else {
            GeometryReader { geo in
                let coverWidth = (geo.size.width - 24) / 3
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(books) { shelfBook in
                        let book = shelfBook.books
                        let saved = SavedBook(from: shelfBook)
                        Button {
                            onBookTapped?(saved.asOpenLibraryBook)
                        } label: {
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
}
