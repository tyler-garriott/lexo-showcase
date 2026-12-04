//
//  SupabaseReadingSessionService.swift
//  lexo
//
//  Created by Tyler Garriott on 4/8/26.
//

import Foundation
import Supabase

final class SupabaseReadingSessionService {
    static let shared = SupabaseReadingSessionService()
    private var supabase: SupabaseClient { SupabaseManager.shared.client }

    private init() {}

    private func isoString(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    // MARK: - Reading Sessions (timer-based)

    func createSession(userID: UUID, bookID: UUID, startedAt: Date) async throws -> UUID {
        let newID = UUID()
        try await supabase
            .from("reading_sessions")
            .insert([
                "id": AnyJSON.string(newID.uuidString),
                "user_id": AnyJSON.string(userID.uuidString),
                "book_id": AnyJSON.string(bookID.uuidString),
                "started_at": AnyJSON.string(isoString(from: startedAt))
            ])
            .execute()

        return newID
    }

    func deleteSession(id: UUID) async throws {
        try await supabase
            .from("reading_sessions")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
    }

    func finalizeSession(
        id: UUID,
        finishedAt: Date,
        durationSeconds: TimeInterval? = nil
    ) async throws {
        var updates: [String: AnyJSON] = [
            "finished_at": .string(isoString(from: finishedAt))
        ]
        if let durationSeconds {
            updates["duration"] = .string("\(Int(durationSeconds)) seconds")
        }
        try await supabase
            .from("reading_sessions")
            .update(updates)
            .eq("id", value: id.uuidString)
            .execute()
    }

    func insertCompletedSession(
        userID: UUID,
        bookID: UUID,
        startedAt: Date,
        finishedAt: Date,
        durationSeconds: TimeInterval? = nil
    ) async throws -> UUID {
        let newID = UUID()
        var payload: [String: AnyJSON] = [
            "id": .string(newID.uuidString),
            "user_id": .string(userID.uuidString),
            "book_id": .string(bookID.uuidString),
            "started_at": .string(isoString(from: startedAt)),
            "finished_at": .string(isoString(from: finishedAt))
        ]
        if let durationSeconds {
            payload["duration"] = .string("\(Int(durationSeconds)) seconds")
        }

        try await supabase
            .from("reading_sessions")
            .insert(payload)
            .execute()

        return newID
    }

    // MARK: - Active Reading Sessions (for followed users + self)

    struct ActiveReaderProfile: Decodable, Sendable {
        let id: UUID
        let username: String
        let displayName: String?
        let avatarURL: String?

        enum CodingKeys: String, CodingKey {
            case id, username
            case displayName = "display_name"
            case avatarURL = "avatar_url"
        }
    }

    struct ActiveReaderBook: Decodable, Sendable {
        let id: UUID
        let title: String
        let author: String?
        let primaryCoverURL: String?

        enum CodingKeys: String, CodingKey {
            case id, title, author
            case primaryCoverURL = "primary_cover_url"
        }
    }

    struct ActiveReader: Identifiable, Sendable {
        let id: UUID
        let userID: UUID
        let bookID: UUID
        let startedAt: String
        let profile: ActiveReaderProfile
        let book: ActiveReaderBook
        var isActive: Bool = true

        var displayName: String {
            profile.displayName ?? profile.username
        }

        var initial: String {
            String(displayName.prefix(1)).uppercased()
        }
    }

    private struct ActiveSessionRow: Decodable {
        let id: UUID
        let userID: UUID
        let bookID: UUID
        let startedAt: String

        enum CodingKeys: String, CodingKey {
            case id
            case userID = "user_id"
            case bookID = "book_id"
            case startedAt = "started_at"
        }
    }

    private struct FollowingRow: Decodable {
        let followingID: UUID

        enum CodingKeys: String, CodingKey {
            case followingID = "following_id"
        }
    }

    func fetchActiveReaders(currentUserID: UUID) async throws -> [ActiveReader] {
        let followRows: [FollowingRow] = try await supabase
            .from("follows")
            .select("following_id")
            .eq("follower_id", value: currentUserID.uuidString)
            .execute()
            .value

        var userIDs = followRows.map(\.followingID.uuidString)
        userIDs.append(currentUserID.uuidString)

        let fourHoursAgo = isoString(from: Date().addingTimeInterval(-4 * 3600))

        let sessions: [ActiveSessionRow] = try await supabase
            .from("reading_sessions")
            .select("id, user_id, book_id, started_at")
            .in("user_id", values: userIDs)
            .is("finished_at", value: nil)
            .gte("started_at", value: fourHoursAgo)
            .order("started_at", ascending: false)
            .execute()
            .value

        guard !sessions.isEmpty else { return [] }

        let uniqueUserIDs = Array(Set(sessions.map(\.userID.uuidString)))
        let uniqueBookIDs = Array(Set(sessions.map(\.bookID.uuidString)))

        let profiles: [ActiveReaderProfile] = try await supabase
            .from("profiles")
            .select("id, username, display_name, avatar_url")
            .in("id", values: uniqueUserIDs)
            .execute()
            .value

        let books: [ActiveReaderBook] = try await supabase
            .from("books")
            .select("id, title, author, primary_cover_url")
            .in("id", values: uniqueBookIDs)
            .execute()
            .value

        let profileMap = Dictionary(uniqueKeysWithValues: profiles.map { ($0.id, $0) })
        let bookMap = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })

        return sessions.compactMap { session in
            guard let profile = profileMap[session.userID],
                  let book = bookMap[session.bookID] else { return nil }
            return ActiveReader(
                id: session.id,
                userID: session.userID,
                bookID: session.bookID,
                startedAt: session.startedAt,
                profile: profile,
                book: book
            )
        }
    }

    // MARK: - Current User's Last Session

    func fetchCurrentUserLastSession(userID: UUID) async throws -> ActiveReader? {
        let rows: [RecentSessionRow] = try await supabase
            .from("reading_sessions")
            .select("id, user_id, book_id, started_at")
            .eq("user_id", value: userID.uuidString)
            .order("started_at", ascending: false)
            .limit(1)
            .execute()
            .value

        guard let session = rows.first else { return nil }

        let profiles: [ActiveReaderProfile] = try await supabase
            .from("profiles")
            .select("id, username, display_name, avatar_url")
            .eq("id", value: userID.uuidString)
            .limit(1)
            .execute()
            .value

        let books: [ActiveReaderBook] = try await supabase
            .from("books")
            .select("id, title, author, primary_cover_url")
            .eq("id", value: session.bookID.uuidString)
            .limit(1)
            .execute()
            .value

        guard let profile = profiles.first, let book = books.first else { return nil }

        return ActiveReader(
            id: session.id,
            userID: session.userID,
            bookID: session.bookID,
            startedAt: session.startedAt,
            profile: profile,
            book: book,
            isActive: false
        )
    }

    // MARK: - Recent Readers (followed users without active sessions)

    private struct RecentSessionRow: Decodable {
        let id: UUID
        let userID: UUID
        let bookID: UUID
        let startedAt: String

        enum CodingKeys: String, CodingKey {
            case id
            case userID = "user_id"
            case bookID = "book_id"
            case startedAt = "started_at"
        }
    }

    func fetchRecentReaders(currentUserID: UUID, excludingUserIDs: [UUID]) async throws -> [ActiveReader] {
        let followRows: [FollowingRow] = try await supabase
            .from("follows")
            .select("following_id")
            .eq("follower_id", value: currentUserID.uuidString)
            .execute()
            .value

        // Only include followed users not already shown as active
        let excludeSet = Set(excludingUserIDs)
        let candidateIDs = followRows
            .map(\.followingID)
            .filter { !excludeSet.contains($0) }

        guard !candidateIDs.isEmpty else { return [] }

        // For each candidate, fetch their most recent finished session
        var recentSessions: [RecentSessionRow] = []

        for userID in candidateIDs {
            let rows: [RecentSessionRow] = try await supabase
                .from("reading_sessions")
                .select("id, user_id, book_id, started_at")
                .eq("user_id", value: userID.uuidString)
                .not("finished_at", operator: .is, value: "null")
                .order("finished_at", ascending: false)
                .limit(1)
                .execute()
                .value

            if let row = rows.first {
                recentSessions.append(row)
            }
        }

        guard !recentSessions.isEmpty else { return [] }

        let uniqueUserIDs = Array(Set(recentSessions.map(\.userID.uuidString)))
        let uniqueBookIDs = Array(Set(recentSessions.map(\.bookID.uuidString)))

        let profiles: [ActiveReaderProfile] = try await supabase
            .from("profiles")
            .select("id, username, display_name, avatar_url")
            .in("id", values: uniqueUserIDs)
            .execute()
            .value

        let books: [ActiveReaderBook] = try await supabase
            .from("books")
            .select("id, title, author, primary_cover_url")
            .in("id", values: uniqueBookIDs)
            .execute()
            .value

        let profileMap = Dictionary(uniqueKeysWithValues: profiles.map { ($0.id, $0) })
        let bookMap = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })

        return recentSessions.compactMap { session in
            guard let profile = profileMap[session.userID],
                  let book = bookMap[session.bookID] else { return nil }
            return ActiveReader(
                id: session.id,
                userID: session.userID,
                bookID: session.bookID,
                startedAt: session.startedAt,
                profile: profile,
                book: book,
                isActive: false
            )
        }
    }

    // MARK: - Reading Events (progress tracking)

    func insertReadingEvent(
        userID: UUID,
        bookID: UUID,
        progressUnit: String,
        progressValue: Double,
        progressMax: Double,
        sessionID: UUID? = nil,
        source: String = "manual"
    ) async throws -> UUID {
        let newID = UUID()
        var payload: [String: AnyJSON] = [
            "id": .string(newID.uuidString),
            "user_id": .string(userID.uuidString),
            "book_id": .string(bookID.uuidString),
            "progress_unit": .string(progressUnit),
            "progress_value": .double(progressValue),
            "progress_max": .double(progressMax),
            "source": .string(source)
        ]
        if let sessionID {
            payload["session_id"] = .string(sessionID.uuidString)
        }

        try await supabase
            .from("reading_events")
            .insert(payload)
            .execute()

        return newID
    }

    // MARK: - Fetch most recent event for a user+book (for unit preference)

    struct RecentEvent: Decodable {
        let progressUnit: String

        enum CodingKeys: String, CodingKey {
            case progressUnit = "progress_unit"
        }
    }

    func fetchMostRecentEvent(userID: UUID, bookID: UUID) async throws -> RecentEvent? {
        let rows: [RecentEvent] = try await supabase
            .from("reading_events")
            .select("progress_unit")
            .eq("user_id", value: userID.uuidString)
            .eq("book_id", value: bookID.uuidString)
            .order("created_at", ascending: false)
            .limit(1)
            .execute()
            .value

        return rows.first
    }

    // MARK: - Fetch latest reading event (for BookDetailView state)

    struct LatestReadingEvent: Decodable {
        let id: UUID
        let progressValue: Double
        let progressMax: Double

        var fraction: Double {
            guard progressMax > 0 else { return 0 }
            return min(max(progressValue / progressMax, 0), 1)
        }

        var isFinished: Bool { fraction >= 1.0 }

        init(id: UUID, progressValue: Double, progressMax: Double) {
            self.id = id
            self.progressValue = progressValue
            self.progressMax = progressMax
        }

        enum CodingKeys: String, CodingKey {
            case id
            case progressValue = "progress_value"
            case progressMax = "progress_max"
        }
    }

    func fetchLatestReadingEvent(userID: UUID, bookID: UUID) async throws -> LatestReadingEvent? {
        let rows: [LatestReadingEvent] = try await supabase
            .from("reading_events")
            .select("id, progress_value, progress_max")
            .eq("user_id", value: userID.uuidString)
            .eq("book_id", value: bookID.uuidString)
            .order("created_at", ascending: false)
            .limit(1)
            .execute()
            .value

        return rows.first
    }

    // MARK: - Delete reading events (and linked posts, likes, comments)

    private struct PostIDRow: Decodable {
        let id: UUID
    }

    func deleteReadThrough(eventIDs: [UUID]) async throws {
        guard !eventIDs.isEmpty else { return }
        let eventIDStrings = eventIDs.map(\.uuidString)

        let posts: [PostIDRow] = try await supabase
            .from("posts")
            .select("id")
            .in("reading_event_id", values: eventIDStrings)
            .execute()
            .value

        if !posts.isEmpty {
            let postIDStrings = posts.map(\.id.uuidString)

            let comments: [PostIDRow] = try await supabase
                .from("comments")
                .select("id")
                .in("post_id", values: postIDStrings)
                .execute()
                .value

            if !comments.isEmpty {
                try await supabase
                    .from("likes")
                    .delete()
                    .in("comment_id", values: comments.map(\.id.uuidString))
                    .execute()
            }

            try await supabase
                .from("likes")
                .delete()
                .in("post_id", values: postIDStrings)
                .execute()

            try await supabase
                .from("comments")
                .delete()
                .in("post_id", values: postIDStrings)
                .execute()

            try await supabase
                .from("posts")
                .delete()
                .in("id", values: postIDStrings)
                .execute()
        }

        try await supabase
            .from("reading_events")
            .delete()
            .in("id", values: eventIDStrings)
            .execute()
    }

    // MARK: - Read-throughs (grouped reading events)

    struct ReadingEventRow: Decodable, Identifiable {
        let id: UUID
        let createdAt: String
        let progressValue: Double
        let progressMax: Double
        let progressUnit: String
        let source: String

        var fraction: Double {
            guard progressMax > 0 else { return 0 }
            return min(max(progressValue / progressMax, 0), 1)
        }

        var date: Date {
            Self.eventDateFormatter.date(from: createdAt) ?? Date()
        }

        enum CodingKeys: String, CodingKey {
            case id
            case createdAt = "created_at"
            case progressValue = "progress_value"
            case progressMax = "progress_max"
            case progressUnit = "progress_unit"
            case source
        }

        private static let eventDateFormatter: ISO8601DateFormatter = {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f
        }()
    }

    struct ReadThrough: Identifiable {
        let id: Int
        let startDate: Date
        let latestDate: Date
        let fraction: Double
        let events: [ReadingEventRow]
        var isFinished: Bool { fraction >= 1.0 }
    }

    func fetchReadThroughs(userID: UUID, bookID: UUID) async throws -> [ReadThrough] {
        let events: [ReadingEventRow] = try await supabase
            .from("reading_events")
            .select("id, created_at, progress_value, progress_max, progress_unit, source")
            .eq("user_id", value: userID.uuidString)
            .eq("book_id", value: bookID.uuidString)
            .order("created_at", ascending: true)
            .execute()
            .value

        return Self.groupIntoReadThroughs(events: events)
    }

    private static let eventDateFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func groupIntoReadThroughs(events: [ReadingEventRow]) -> [ReadThrough] {
        guard !events.isEmpty else { return [] }

        var result: [ReadThrough] = []
        var groupStart = 0

        for i in 1..<events.count {
            if events[i].progressValue == 0 {
                let slice = Array(events[groupStart..<i])
                let first = slice.first!
                let last = slice.last!
                result.append(ReadThrough(
                    id: result.count + 1,
                    startDate: eventDateFormatter.date(from: first.createdAt) ?? Date(),
                    latestDate: eventDateFormatter.date(from: last.createdAt) ?? Date(),
                    fraction: last.fraction,
                    events: slice
                ))
                groupStart = i
            }
        }

        let slice = Array(events[groupStart...])
        let first = slice.first!
        let last = slice.last!
        result.append(ReadThrough(
            id: result.count + 1,
            startDate: eventDateFormatter.date(from: first.createdAt) ?? Date(),
            latestDate: eventDateFormatter.date(from: last.createdAt) ?? Date(),
            fraction: last.fraction,
            events: slice
        ))

        return result
    }

    // MARK: - Reading Streak

    struct ReadingStreak {
        let count: Int
        let lastSevenDays: [Bool]  // index 0 = 6 days ago, index 6 = today
        let readToday: Bool

        static let empty = ReadingStreak(count: 0, lastSevenDays: Array(repeating: false, count: 7), readToday: false)
    }

    func fetchReadingStreak(userID: UUID) async throws -> ReadingStreak {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let sixtyDaysAgo = calendar.date(byAdding: .day, value: -60, to: today) else {
            return .empty
        }

        struct DateOnly: Decodable {
            let createdAt: String
            enum CodingKeys: String, CodingKey { case createdAt = "created_at" }
        }
        struct SessionDate: Decodable {
            let finishedAt: String
            enum CodingKeys: String, CodingKey { case finishedAt = "finished_at" }
        }

        let altFormatter: ISO8601DateFormatter = {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime]
            return f
        }()

        func parseDate(_ s: String) -> Date? {
            Self.eventDateFormatter.date(from: s) ?? altFormatter.date(from: s)
        }

        async let eventRows: [DateOnly] = supabase
            .from("reading_events")
            .select("created_at")
            .eq("user_id", value: userID.uuidString)
            .gte("created_at", value: isoString(from: sixtyDaysAgo))
            .execute()
            .value

        async let sessionRows: [SessionDate] = supabase
            .from("reading_sessions")
            .select("finished_at")
            .eq("user_id", value: userID.uuidString)
            .not("finished_at", operator: .is, value: "null")
            .gte("finished_at", value: isoString(from: sixtyDaysAgo))
            .execute()
            .value

        let (events, sessions) = try await (eventRows, sessionRows)

        var readDays = Set<Date>()
        for e in events {
            if let d = parseDate(e.createdAt) { readDays.insert(calendar.startOfDay(for: d)) }
        }
        for s in sessions {
            if let d = parseDate(s.finishedAt) { readDays.insert(calendar.startOfDay(for: d)) }
        }

        let readToday = readDays.contains(today)
        var streak = 0
        var checkDay = readToday ? today : (calendar.date(byAdding: .day, value: -1, to: today) ?? today)
        while readDays.contains(checkDay) {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: checkDay) else { break }
            checkDay = prev
        }

        let lastSevenDays: [Bool] = (0..<7).map { offset in
            guard let day = calendar.date(byAdding: .day, value: -(6 - offset), to: today) else { return false }
            return readDays.contains(day)
        }

        return ReadingStreak(count: streak, lastSevenDays: lastSevenDays, readToday: readToday)
    }
}
