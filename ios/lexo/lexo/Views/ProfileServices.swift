//
//  ProfileServices.swift
//  lexo
//
//  Service layer for the profile screen:
//    - ProfileGoals          model + clamps/defaults
//    - ProfileGoalsService   reads/writes goal config from `profiles`
//    - ProfileProgressService  aggregates reading activity from Supabase
//

import Foundation
import Supabase

// MARK: - ProfileGoals Model

/// A snapshot of the current user's goal configuration.
/// `yearlyBookGoal == nil` means the user has never set a yearly goal.
struct ProfileGoals: Equatable {
    var dailyMinuteGoal: Int
    var yearlyBookGoal: Int?
    var yearlyBookGoalYear: Int?

    static let defaultDailyMinutes = 30
    static let defaultYearlyBooks = 12

    static let dailyMinutesRange: ClosedRange<Int> = 5...360
    static let yearlyBooksRange: ClosedRange<Int> = 1...500
}

/// Partial-update payload. Any nil field is omitted from the Supabase
/// UPDATE, so callers can touch one goal at a time without clobbering
/// the other.
private struct GoalsUpdate: Encodable {
    let daily_minute_goal: Int?
    let yearly_book_goal: Int?
    let yearly_book_goal_year: Int?
}

// MARK: - ProfileGoalsService

final class ProfileGoalsService {
    private let client = SupabaseManager.shared.client

    // MARK: Read

    func fetchGoals(userID: UUID) async throws -> ProfileGoals {
        struct Row: Decodable {
            let daily_minute_goal: Int?
            let yearly_book_goal: Int?
            let yearly_book_goal_year: Int?
        }

        let rows: [Row] = try await client
            .from("profiles")
            .select("daily_minute_goal, yearly_book_goal, yearly_book_goal_year")
            .eq("id", value: userID)
            .limit(1)
            .execute()
            .value

        guard let row = rows.first else {
            return ProfileGoals(
                dailyMinuteGoal: ProfileGoals.defaultDailyMinutes,
                yearlyBookGoal: nil,
                yearlyBookGoalYear: nil
            )
        }

        return ProfileGoals(
            dailyMinuteGoal: row.daily_minute_goal ?? ProfileGoals.defaultDailyMinutes,
            yearlyBookGoal: row.yearly_book_goal,
            yearlyBookGoalYear: row.yearly_book_goal_year
        )
    }

    // MARK: Write

    func updateDailyMinuteGoal(_ minutes: Int, userID: UUID) async throws {
        let clamped = min(max(minutes, ProfileGoals.dailyMinutesRange.lowerBound),
                          ProfileGoals.dailyMinutesRange.upperBound)
        let payload = GoalsUpdate(
            daily_minute_goal: clamped,
            yearly_book_goal: nil,
            yearly_book_goal_year: nil
        )
        try await client
            .from("profiles")
            .update(payload)
            .eq("id", value: userID)
            .execute()
    }

    func updateYearlyBookGoal(_ books: Int, userID: UUID) async throws {
        let clamped = min(max(books, ProfileGoals.yearlyBooksRange.lowerBound),
                          ProfileGoals.yearlyBooksRange.upperBound)
        let currentYear = Calendar.current.component(.year, from: Date())
        let payload = GoalsUpdate(
            daily_minute_goal: nil,
            yearly_book_goal: clamped,
            yearly_book_goal_year: currentYear
        )
        try await client
            .from("profiles")
            .update(payload)
            .eq("id", value: userID)
            .execute()
    }

    func updateYearlyGoalYear(_ year: Int, userID: UUID) async throws {
        let payload = GoalsUpdate(
            daily_minute_goal: nil,
            yearly_book_goal: nil,
            yearly_book_goal_year: year
        )
        try await client
            .from("profiles")
            .update(payload)
            .eq("id", value: userID)
            .execute()
    }
}

// MARK: - ProfileProgressService

final class ProfileProgressService {
    private let client = SupabaseManager.shared.client

    // MARK: Today's minutes

    func minutesReadToday(userID: UUID) async throws -> Double {
        struct Row: Decodable {
            let duration: String?
            let started_at: String?
            let finished_at: String?
        }

        let startOfToday = Calendar.current.startOfDay(for: Date())
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let startISO = isoFormatter.string(from: startOfToday)

        let rows: [Row] = try await client
            .from("reading_sessions")
            .select("duration, started_at, finished_at")
            .eq("user_id", value: userID)
            .gte("finished_at", value: startISO)
            .execute()
            .value

        let totalSeconds: Double = rows.reduce(0) { running, row in
            running + Self.parseIntervalSeconds(
                duration: row.duration,
                startedAt: row.started_at,
                finishedAt: row.finished_at,
                isoFormatter: isoFormatter
            )
        }

        return totalSeconds / 60.0
    }

    private static func parseIntervalSeconds(
        duration: String?,
        startedAt: String?,
        finishedAt: String?,
        isoFormatter: ISO8601DateFormatter
    ) -> Double {
        if let duration, duration.contains("seconds") {
            let numeric = duration.replacingOccurrences(of: "seconds", with: "")
                .trimmingCharacters(in: .whitespaces)
            if let seconds = Double(numeric) {
                return seconds
            }
        }
        if let duration, duration.contains(":") {
            let parts = duration.split(separator: ":").compactMap { Double($0) }
            if parts.count == 3 {
                return parts[0] * 3600 + parts[1] * 60 + parts[2]
            }
        }
        if let startedAt, let finishedAt,
           let s = isoFormatter.date(from: startedAt),
           let f = isoFormatter.date(from: finishedAt) {
            return max(0, f.timeIntervalSince(s))
        }
        return 0
    }

    // MARK: Books read this year

    func booksReadThisYear(userID: UUID) async throws -> Int {
        let year = Calendar.current.component(.year, from: Date())
        return try await booksRead(in: year, userID: userID).count
    }

    func booksRead(in year: Int, userID: UUID) async throws -> [UUID] {
        struct Row: Decodable {
            let book_id: UUID
        }

        guard let startOfYear = Calendar.current.date(
            from: DateComponents(year: year, month: 1, day: 1)
        ), let startOfNextYear = Calendar.current.date(
            from: DateComponents(year: year + 1, month: 1, day: 1)
        ) else {
            return []
        }

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let rows: [Row] = try await client
            .from("shelf_books")
            .select("book_id")
            .eq("user_id", value: userID)
            .eq("reading_status", value: "read")
            .gte("finished_at", value: isoFormatter.string(from: startOfYear))
            .lt("finished_at", value: isoFormatter.string(from: startOfNextYear))
            .execute()
            .value

        return rows.map(\.book_id)
    }

    // MARK: All-time books read

    func totalBooksRead(userID: UUID) async throws -> Int {
        struct Row: Decodable { let book_id: UUID }
        let rows: [Row] = try await client
            .from("shelf_books")
            .select("book_id")
            .eq("user_id", value: userID)
            .eq("reading_status", value: "read")
            .execute()
            .value
        return rows.count
    }

    // MARK: Average days to finish

    func averageDaysToFinish(userID: UUID) async throws -> Double {
        struct Row: Decodable {
            let startedAt: String?
            let finishedAt: String?
            enum CodingKeys: String, CodingKey {
                case startedAt = "started_at"
                case finishedAt = "finished_at"
            }
        }
        let rows: [Row] = try await client
            .from("shelf_books")
            .select("started_at, finished_at")
            .eq("user_id", value: userID)
            .eq("reading_status", value: "read")
            .not("started_at", operator: .is, value: "null")
            .not("finished_at", operator: .is, value: "null")
            .execute()
            .value

        let iso1: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
        let iso2: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f }()
        func parse(_ s: String) -> Date? { iso1.date(from: s) ?? iso2.date(from: s) }

        let durations: [Double] = rows.compactMap { row in
            guard let s = row.startedAt, let f = row.finishedAt,
                  let start = parse(s), let finish = parse(f), finish > start else { return nil }
            return finish.timeIntervalSince(start) / 86400.0
        }
        guard !durations.isEmpty else { return 0 }
        return durations.reduce(0, +) / Double(durations.count)
    }

    // MARK: Reading activity dates (last 12 months)

    func readingActivityDates(userID: UUID) async throws -> [Date] {
        struct Row: Decodable {
            let createdAt: String
            enum CodingKeys: String, CodingKey { case createdAt = "created_at" }
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let yearAgo = Calendar.current.date(byAdding: .year, value: -1, to: Date()) ?? Date()

        let rows: [Row] = try await client
            .from("reading_events")
            .select("created_at")
            .eq("user_id", value: userID)
            .gte("created_at", value: iso.string(from: yearAgo))
            .execute()
            .value

        let iso2: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f }()
        return rows.compactMap { iso.date(from: $0.createdAt) ?? iso2.date(from: $0.createdAt) }
    }

    // MARK: Books read this year (with full details for covers)

    func booksReadThisYearWithDetails(userID: UUID) async throws -> [DatabaseShelfBook] {
        let year = Calendar.current.component(.year, from: Date())

        guard let startOfYear = Calendar.current.date(
            from: DateComponents(year: year, month: 1, day: 1)
        ), let startOfNextYear = Calendar.current.date(
            from: DateComponents(year: year + 1, month: 1, day: 1)
        ) else {
            return []
        }

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let rows: [DatabaseShelfBook] = try await client
            .from("shelf_books")
            .select("""
                id,
                user_id,
                book_id,
                added_at,
                reading_status,
                rating,
                review,
                number_of_pages,
                current_page,
                started_at,
                finished_at,
                last_read_at,
                read_number,
                books(
                    id,
                    title,
                    author,
                    primary_cover_url,
                    published_date,
                    created_at,
                    updated_at,
                    isbn10,
                    isbn13,
                    work_key,
                    review_count,
                    average_rating,
                    cover_urls,
                    publisher,
                    number_of_pages,
                    first_publish_year
                )
                """)
            .eq("user_id", value: userID)
            .eq("reading_status", value: "read")
            .gte("finished_at", value: isoFormatter.string(from: startOfYear))
            .lt("finished_at", value: isoFormatter.string(from: startOfNextYear))
            .order("finished_at", ascending: false)
            .execute()
            .value

        return rows
    }

    // MARK: Reading activity for a specific month (with book covers)

    struct DayBookInfo {
        let bookID: UUID
        let title: String
        let author: String?
        let primaryCoverURL: String?
    }

    func readingActivityForMonth(userID: UUID, year: Int, month: Int) async throws -> [Int: DayBookInfo] {
        struct EventRow: Decodable {
            let createdAt: String
            let bookID: UUID

            enum CodingKeys: String, CodingKey {
                case createdAt = "created_at"
                case bookID = "book_id"
            }
        }

        struct BookRow: Decodable {
            let id: UUID
            let title: String
            let author: String?
            let primaryCoverURL: String?

            enum CodingKeys: String, CodingKey {
                case id, title, author
                case primaryCoverURL = "primary_cover_url"
            }
        }

        let calendar = Calendar.current
        guard let startOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let startOfNextMonth = calendar.date(byAdding: .month, value: 1, to: startOfMonth)
        else { return [:] }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let iso2 = ISO8601DateFormatter()
        iso2.formatOptions = [.withInternetDateTime]

        // Step 1: Fetch reading events for the month
        let events: [EventRow] = try await client
            .from("reading_events")
            .select("created_at, book_id")
            .eq("user_id", value: userID)
            .gte("created_at", value: iso.string(from: startOfMonth))
            .lt("created_at", value: iso.string(from: startOfNextMonth))
            .order("created_at", ascending: false)
            .execute()
            .value

        guard !events.isEmpty else { return [:] }

        // Step 2: Collect unique book IDs and fetch book details
        let uniqueBookIDs = Array(Set(events.map(\.bookID)))
        let bookIDStrings = uniqueBookIDs.map(\.uuidString)

        let books: [BookRow] = try await client
            .from("books")
            .select("id, title, author, primary_cover_url")
            .in("id", values: bookIDStrings)
            .execute()
            .value

        let booksByID = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })

        // Step 3: Map events to days, picking the most recent book per day
        var result: [Int: DayBookInfo] = [:]
        for event in events {
            guard let date = iso.date(from: event.createdAt) ?? iso2.date(from: event.createdAt) else { continue }
            let day = calendar.component(.day, from: date)
            if result[day] == nil, let book = booksByID[event.bookID] {
                result[day] = DayBookInfo(
                    bookID: book.id,
                    title: book.title,
                    author: book.author,
                    primaryCoverURL: book.primaryCoverURL
                )
            }
        }
        return result
    }
}
