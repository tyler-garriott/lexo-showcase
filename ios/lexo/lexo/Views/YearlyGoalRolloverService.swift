//
//  YearlyGoalRolloverService.swift
//  lexo
//
//  When a new calendar year begins, archive the previous year's
//  completed books into a custom list named "<year> Read" (e.g.
//  "2026 Read"), so that the yearly-books ring can reset cleanly
//  without losing history.
//
//  How it works:
//    1. On ProfileView.task, compare current year vs.
//       profiles.yearly_book_goal_year.
//    2. If current year is newer, run `performRolloverIfNeeded(...)`.
//    3. That method fetches the prior year's read books, creates (or
//       reuses) a UserList named "<previousYear> Read", adds each book
//       to it, then stamps profiles.yearly_book_goal_year to the new
//       year so we don't run this again until next January.
//
//  Guardrails:
//    - Only runs when yearlyBookGoal is non-nil (i.e. the user has
//      actually set a goal at least once — otherwise there's nothing
//      meaningful to archive).
//    - Uses an idempotent "find-or-create" pattern on the list name, so
//      accidental double-runs don't create duplicate lists.
//    - Called once per app launch from ProfileView; safe to call more
//      than once per launch but wasteful.
//

import Foundation
import Supabase

final class YearlyGoalRolloverService {
    private let progressService: ProfileProgressService
    private let goalsService: ProfileGoalsService
    private let client = SupabaseManager.shared.client

    init(
        progressService: ProfileProgressService = ProfileProgressService(),
        goalsService: ProfileGoalsService = ProfileGoalsService()
    ) {
        self.progressService = progressService
        self.goalsService = goalsService
    }

    /// Runs the rollover if (and only if) it's needed for this user.
    /// Returns the name of the archived list if one was created/reused,
    /// or nil if no rollover was performed.
    @discardableResult
    func performRolloverIfNeeded(
        goals: ProfileGoals,
        userID: UUID
    ) async throws -> String? {
        // Nothing to do if the user has never set a yearly goal.
        guard let goal = goals.yearlyBookGoal, goal > 0 else { return nil }

        let currentYear = Calendar.current.component(.year, from: Date())
        let storedYear = goals.yearlyBookGoalYear ?? currentYear

        // Already up to date.
        guard currentYear > storedYear else { return nil }

        // Archive each past year between storedYear and currentYear - 1
        // inclusive. Usually this is a single year, but if someone
        // doesn't open the app for 14 months we still want to do the
        // right thing.
        var lastArchivedName: String?
        for year in storedYear..<currentYear {
            let name = "\(year) Read"
            let bookIDs = try await progressService.booksRead(in: year, userID: userID)
            if !bookIDs.isEmpty {
                try await archive(bookIDs: bookIDs, into: name, userID: userID)
                lastArchivedName = name
            }
        }

        // Stamp the year forward regardless of whether any books were
        // archived — otherwise we'd re-run this on every app launch
        // for users with empty past years.
        try await goalsService.updateYearlyGoalYear(currentYear, userID: userID)

        return lastArchivedName
    }

    // MARK: - Private

    /// Finds an existing list with this name for this user, or creates
    /// one. Then inserts any missing books into it.
    private func archive(
        bookIDs: [UUID],
        into listName: String,
        userID: UUID
    ) async throws {
        let listID = try await findOrCreateList(named: listName, userID: userID)
        try await insertBooksIfMissing(bookIDs: bookIDs, listID: listID)
    }

    private func findOrCreateList(named name: String, userID: UUID) async throws -> UUID {
        // Look for an existing list with this exact name first.
        let existing: [UserList] = try await client
            .from("lists")
            .select("id, user_id, name, description, is_public, book_count, created_at, updated_at")
            .eq("user_id", value: userID)
            .ilike("name", pattern: name)
            .limit(1)
            .execute()
            .value

        if let list = existing.first {
            return list.id
        }

        // Create it. We bypass SupabaseListRepository's create method
        // because that one has reserved-name + dedupe logic that would
        // fight us (and we've already deduped above).
        struct ListInsert: Encodable {
            let user_id: UUID
            let name: String
        }
        let payload = ListInsert(user_id: userID, name: name)
        let inserted: [UserList] = try await client
            .from("lists")
            .insert(payload)
            .select("id, user_id, name, description, is_public, book_count, created_at, updated_at")
            .execute()
            .value

        guard let newList = inserted.first else {
            throw ListRepositoryError.invalidName
        }
        return newList.id
    }

    /// Upserts each book into the list, skipping ones already present.
    private func insertBooksIfMissing(bookIDs: [UUID], listID: UUID) async throws {
        for bookID in bookIDs {
            let row = DatabaseListBook(
                id: nil,
                listID: listID,
                bookID: bookID,
                addedAt: nil,
                notes: nil,
                position: nil
            )
            try await client
                .from("list_books")
                .upsert(row, onConflict: "list_id,book_id")
                .execute()
        }
    }
}
