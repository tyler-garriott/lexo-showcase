//
//  ReadingSessionManager.swift
//  lexo
//
//  Manages the active reading session state globally, so both the
//  full-screen reading view and the mini "now reading" bar can
//  react to changes.
//

import Foundation
import SwiftUI
import ActivityKit
import Auth
import Supabase

@Observable
final class ReadingSessionManager {

    // MARK: - Persisted Session (for crash recovery)

    struct PersistedSession: Codable {
        let sessionID: UUID
        let databaseBookID: UUID
        let bookKey: String
        let bookTitle: String
        let bookAuthor: String
        let bookCoverI: Int?
        let bookNumberOfPages: Int?
        let startDate: Date
        let accumulatedDuration: TimeInterval
        let isPaused: Bool
        let sharedCoverFilename: String?
        let sharedSmallCoverFilename: String?
    }

    private static let persistenceKey = "activeReadingSession"

    // MARK: - State
    var isActive = false
    var book: OpenLibraryBook?
    var startDate: Date?
    var coverImage: Image?
    var averageColor: Color?
    var showFullScreen = false
    var showPagePrompt = false

    // Pause / Resume
    var isPaused = false
    /// Total seconds accumulated from previous (completed) segments.
    var accumulatedDuration: TimeInterval = 0
    /// The start of the current running segment (nil when paused).
    var currentSegmentStart: Date?

    // Live Activity
    var currentActivity: Activity<ReadingSessionAttributes>?
    var sharedCoverFilename: String?
    var sharedSmallCoverFilename: String?
    private var liveActivityBaseDate: Date?

    // Exposed for LogProgressView
    var sessionID: UUID?
    var databaseBookID: UUID?
    private let service = SupabaseReadingSessionService.shared
    private let userBookService = SupabaseUserBookService()

    private var persistTimer: Timer?

    init() {}

    // MARK: - Elapsed

    /// Total active reading time in seconds (excludes paused time).
    var totalDuration: TimeInterval {
        var total = accumulatedDuration
        if let segStart = currentSegmentStart, !isPaused {
            total += Date().timeIntervalSince(segStart)
        }
        return total
    }

    var elapsedFormatted: String {
        let elapsed = Int(totalDuration)
        let hours = elapsed / 3600
        let minutes = (elapsed % 3600) / 60
        let seconds = elapsed % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    /// Formatted string for the NowReadingBar (same format, separate accessor for clarity).
    static func format(duration: TimeInterval) -> String {
        let elapsed = Int(duration)
        let hours = elapsed / 3600
        let minutes = (elapsed % 3600) / 60
        let seconds = elapsed % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    // MARK: - Persistence Helpers

    private func persistState() {
        guard let sessionID, let databaseBookID, let book, let startDate else { return }
        let persisted = PersistedSession(
            sessionID: sessionID,
            databaseBookID: databaseBookID,
            bookKey: book.key,
            bookTitle: book.title,
            bookAuthor: book.authorsDisplay,
            bookCoverI: book.coverI,
            bookNumberOfPages: book.numberOfPagesMedian,
            startDate: startDate,
            accumulatedDuration: totalDuration,
            isPaused: isPaused,
            sharedCoverFilename: sharedCoverFilename,
            sharedSmallCoverFilename: sharedSmallCoverFilename
        )
        if let data = try? JSONEncoder().encode(persisted) {
            UserDefaults.standard.set(data, forKey: Self.persistenceKey)
        }
    }

    private func clearPersistedState() {
        UserDefaults.standard.removeObject(forKey: Self.persistenceKey)
        stopPersistTimer()
    }

    private func startPersistTimer() {
        stopPersistTimer()
        persistTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.persistState()
        }
    }

    private func stopPersistTimer() {
        persistTimer?.invalidate()
        persistTimer = nil
    }

    // MARK: - Orphan Recovery

    func restoreOrphanedSession() -> PersistedSession? {
        guard !isActive,
              let data = UserDefaults.standard.data(forKey: Self.persistenceKey),
              let persisted = try? JSONDecoder().decode(PersistedSession.self, from: data)
        else { return nil }
        return persisted
    }

    @MainActor
    func resumeFromPersisted(_ persisted: PersistedSession) {
        self.sessionID = persisted.sessionID
        self.databaseBookID = persisted.databaseBookID
        let restoredBook = OpenLibraryBook(
            key: persisted.bookKey,
            title: persisted.bookTitle,
            authorName: [persisted.bookAuthor],
            firstPublishYear: nil,
            coverI: persisted.bookCoverI,
            isbn: nil,
            publisher: nil,
            numberOfPagesMedian: persisted.bookNumberOfPages,
            ratingsAverage: nil
        )
        self.book = restoredBook
        self.startDate = persisted.startDate
        self.accumulatedDuration = persisted.accumulatedDuration
        self.sharedCoverFilename = persisted.sharedCoverFilename
        self.sharedSmallCoverFilename = persisted.sharedSmallCoverFilename
        self.isActive = true
        self.showFullScreen = false

        if persisted.isPaused {
            self.isPaused = true
            self.currentSegmentStart = nil
            self.liveActivityBaseDate = persisted.startDate.addingTimeInterval(-persisted.accumulatedDuration)
        } else {
            self.isPaused = false
            self.currentSegmentStart = Date()
            self.liveActivityBaseDate = Date().addingTimeInterval(-persisted.accumulatedDuration)
        }

        startPersistTimer()

        if let coverID = persisted.bookCoverI,
           let url = CoverURLHelper.url(for: coverID, size: .large) {
            Task {
                await loadCoverImage(from: url)
            }
        }
    }

    @MainActor
    private func loadCoverImage(from url: URL) async {
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let uiImage = UIImage(data: data) {
                self.coverImage = Image(uiImage: uiImage)
                if let uiColor = uiImage.averageColor {
                    self.averageColor = Color(uiColor)
                }
            }
        } catch {
            print("[ReadingSession] Cover image load failed: \(error)")
        }
    }

    /// Discard an orphaned session by ID without affecting in-memory state.
    @MainActor
    func discardOrphaned(sessionID: UUID) async {
        do {
            try await service.deleteSession(id: sessionID)
        } catch {
            print("[ReadingSession] Delete orphaned session failed: \(error)")
        }
        clearPersistedState()
    }

    // MARK: - Start
    @MainActor
    func start(
        book: OpenLibraryBook,
        databaseBookID: UUID,
        coverImage: Image?,
        averageColor: Color?,
        sharedCoverFilename: String?,
        sharedSmallCoverFilename: String?
    ) async {
        let now = Date()

        self.book = book
        self.databaseBookID = databaseBookID
        self.coverImage = coverImage
        self.averageColor = averageColor
        self.sharedCoverFilename = sharedCoverFilename
        self.sharedSmallCoverFilename = sharedSmallCoverFilename
        self.startDate = now
        self.isActive = true
        self.showFullScreen = true
        self.isPaused = false
        self.accumulatedDuration = 0
        self.currentSegmentStart = now
        self.liveActivityBaseDate = now

        if let userID = SupabaseManager.shared.client.auth.currentUser?.id {
            do {
                sessionID = try await service.createSession(
                    userID: userID,
                    bookID: databaseBookID,
                    startedAt: now
                )
            } catch {
                print("[ReadingSession] Create session failed: \(error)")
            }
        }

        persistState()
        startPersistTimer()

        // Live Activity
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = ReadingSessionAttributes(bookID: book.key)
        let state = ReadingSessionAttributes.ContentState(
            startDate: now,
            title: book.title,
            author: book.authorsDisplay,
            coverFilename: sharedCoverFilename,
            smallCoverFilename: sharedSmallCoverFilename,
            elapsedDuration: 0,
            isPaused: false
        )
        do {
            currentActivity = try Activity.request(
                attributes: attributes,
                content: .init(state: state, staleDate: nil)
            )
        } catch {
            print("[ReadingSession] Live activity failed: \(error)")
        }
    }
    @MainActor
    private func currentCoverFilename() -> String? {
        currentActivity?.content.state.coverFilename ?? sharedCoverFilename
    }

    @MainActor
    private func currentSmallCoverFilename() -> String? {
        currentActivity?.content.state.smallCoverFilename ?? sharedSmallCoverFilename
    }

    @MainActor
    private func updateLiveActivity() async {
        guard let currentActivity, let book else { return }

        let elapsed = totalDuration
        let baseDate = isPaused
            ? (liveActivityBaseDate ?? Date().addingTimeInterval(-elapsed))
            : Date().addingTimeInterval(-elapsed)

        liveActivityBaseDate = baseDate

        let state = ReadingSessionAttributes.ContentState(
            startDate: baseDate,
            title: book.title,
            author: book.authorsDisplay,
            coverFilename: currentCoverFilename(),
            smallCoverFilename: currentSmallCoverFilename(),
            elapsedDuration: elapsed,
            isPaused: isPaused
        )

        await currentActivity.update(.init(state: state, staleDate: nil))
    }

    // MARK: - Pause / Resume

    func pause() {
        guard !isPaused, let segStart = currentSegmentStart else { return }
        accumulatedDuration += Date().timeIntervalSince(segStart)
        currentSegmentStart = nil
        isPaused = true
        liveActivityBaseDate = Date().addingTimeInterval(-accumulatedDuration)
        persistState()
        Task { @MainActor in
            await updateLiveActivity()
        }
    }

    func resume() {
        guard isPaused else { return }
        currentSegmentStart = Date()
        isPaused = false
        liveActivityBaseDate = Date().addingTimeInterval(-accumulatedDuration)
        persistState()
        Task { @MainActor in
            await updateLiveActivity()
        }
    }

    func togglePause() {
        if isPaused { resume() } else { pause() }
    }

    // MARK: - Stop flow

    /// Called by the finish button — shows the page prompt.
    func requestStop() {
        // If running, capture the current segment before stopping
        if !isPaused, let segStart = currentSegmentStart {
            accumulatedDuration += Date().timeIntervalSince(segStart)
            currentSegmentStart = nil
        }
        isPaused = true
        showPagePrompt = true
        liveActivityBaseDate = Date().addingTimeInterval(-accumulatedDuration)
        persistState()
        Task { @MainActor in
            await updateLiveActivity()
        }
    }

    /// Called when the user discards a session without saving progress.
    /// Deletes the orphaned reading_sessions row, then tears down the UI.
    @MainActor
    func discard() async {
        if let sessionID {
            do {
                try await service.deleteSession(id: sessionID)
            } catch {
                print("[ReadingSession] Delete discarded session failed: \(error)")
            }
        }
        clearPersistedState()
        await confirmStop()
    }

    /// Called after the user finishes logging progress via LogProgressView.
    /// LogProgressView handles all DB updates; this just tears down the UI.
    @MainActor
    func confirmStop() async {
        clearPersistedState()

        // End Live Activity
        if let currentActivity {
            let finalState = ReadingSessionAttributes.ContentState(
                startDate: liveActivityBaseDate ?? Date().addingTimeInterval(-accumulatedDuration),
                title: book?.title ?? "",
                author: book?.authorsDisplay ?? "",
                coverFilename: currentCoverFilename(),
                smallCoverFilename: currentSmallCoverFilename(),
                elapsedDuration: accumulatedDuration,
                isPaused: true
            )
            await currentActivity.end(
                .init(state: finalState, staleDate: nil),
                dismissalPolicy: .immediate
            )
            self.currentActivity = nil
        }

        // 1. Dismiss the full-screen cover and hide the tab bar accessory together
        showFullScreen = false
        isActive = false

        // 2. Wait for dismiss animation, then clean up
        try? await Task.sleep(for: .milliseconds(600))
        showPagePrompt = false
        book = nil
        startDate = nil
        coverImage = nil
        averageColor = nil
        sessionID = nil
        databaseBookID = nil
        isPaused = false
        accumulatedDuration = 0
        currentSegmentStart = nil
        sharedCoverFilename = nil
        sharedSmallCoverFilename = nil
        liveActivityBaseDate = nil
    }

    // MARK: - Preview
    static func preview() -> ReadingSessionManager {
        let manager = ReadingSessionManager()
        manager.isActive = true
        manager.startDate = Date()
        manager.book = OpenLibraryBook(
            key: "/works/preview",
            title: "The Great Gatsby",
            authorName: ["F. Scott Fitzgerald"],
            firstPublishYear: 1925,
            coverI: nil,
            isbn: nil,
            publisher: nil,
            numberOfPagesMedian: 180,
            ratingsAverage: 4.2
        )
        return manager
    }
}
