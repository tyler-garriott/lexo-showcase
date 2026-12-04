//
//  OpenLibraryService.swift
//  lexo
//
//  Networking service for the OpenLibrary Search API with in-memory caching.
//

import Foundation

// MARK: - Search Result Filtering

/// Tweakable thresholds for filtering low-quality OpenLibrary results.
/// Lower `maxPenalty` = stricter filtering. Increase individual penalties to
/// weigh specific signals more heavily.
enum SearchResultFilter {

    // MARK: Penalty weights

    static let noAuthorPenalty    = 2
    static let noCoverPenalty     = 1
    static let noISBNPenalty      = 1
    static let lowEditionPenalty  = 1
    static let lowRatingsPenalty  = 3
    static let shortTitlePenalty  = 2

    // MARK: Thresholds

    /// Books with fewer editions than this incur `lowEditionPenalty`.
    static let lowEditionThreshold = 1

    /// Books with fewer ratings than this incur `lowRatingsPenalty`.
    static let lowRatingsThreshold = 5

    /// Titles shorter than this character count incur `shortTitlePenalty`.
    static let shortTitleThreshold = 2

    /// A book is filtered out when its total penalty >= this value.
    static let maxPenalty = 3

    // MARK: Filter

    static func filter(_ books: [OpenLibraryBook]) -> [OpenLibraryBook] {
        books.filter { penalty(for: $0) < maxPenalty }
    }

    static func penalty(for book: OpenLibraryBook) -> Int {
        var p = 0
        if book.authorName == nil || book.authorName?.isEmpty == true { p += noAuthorPenalty }
        if book.coverI == nil { p += noCoverPenalty }
        if book.isbn == nil || book.isbn?.isEmpty == true { p += noISBNPenalty }
        if (book.editionCount ?? 0) < lowEditionThreshold { p += lowEditionPenalty }
        if (book.ratingsCount ?? 0) < lowRatingsThreshold { p += lowRatingsPenalty }
        if book.title.count < shortTitleThreshold { p += shortTitlePenalty }
        return p
    }
}

private struct OpenLibraryTrendingResponse: Decodable {
    let works: [OpenLibraryBook]
}

@MainActor
@Observable
final class OpenLibraryService {

    // MARK: - Observed state

    var results: [OpenLibraryBook] = []
    var isLoading = false
    var errorMessage: String?

    var trendingWeekly: [OpenLibraryBook] = []
    var isTrendingLoading = false

    var newReleases: [OpenLibraryBook] = []
    var isNewReleasesLoading = false

    static let genres: [(id: String, title: String, icon: String)] = [
        ("science_fiction", "Science Fiction", "sparkles"),
        ("fantasy", "Fantasy", "wand.and.stars"),
        ("mystery", "Mystery & Thriller", "magnifyingglass"),
        ("romance", "Romance", "heart.fill"),
        ("historical_fiction", "Historical Fiction", "clock.arrow.circlepath"),
        ("horror", "Horror", "moon.fill"),
        ("biography", "Biography", "person.fill"),
        ("self-help", "Self-Help", "lightbulb.fill"),
        ("poetry", "Poetry", "text.quote"),
        ("philosophy", "Philosophy", "brain.head.profile"),
    ]

    // MARK: - Private

    /// In-memory cache keyed by the lowercased, trimmed query string.
    private var cache: [String: CachedResponse] = [:]

    /// How long a cached response stays valid (5 minutes).
    private let cacheTTL: TimeInterval = 300

    /// Task handle for the current in-flight search (allows cancellation).
    private var searchTask: Task<Void, Never>?

    /// Debounce delay before firing a network request.
    private let debounceDelay: Duration = .milliseconds(400)

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    // MARK: - Cache entry

    private struct CachedResponse {
        let books: [OpenLibraryBook]
        let date: Date
    }

    // MARK: - Public API

    /// Call this every time the search text changes.  It debounces and caches
    /// automatically.
    func search(query: String) {
        // Cancel any pending request.
        searchTask?.cancel()

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            isLoading = false
            errorMessage = nil
            return
        }

        let cacheKey = trimmed.lowercased()

        // Return cached results if still valid.
        if let cached = cache[cacheKey],
           Date().timeIntervalSince(cached.date) < cacheTTL {
            results = cached.books
            isLoading = false
            errorMessage = nil
            return
        }

        isLoading = true
        errorMessage = nil

        searchTask = Task {
            // Debounce: wait a short period so we don't fire on every keystroke.
            try? await Task.sleep(for: debounceDelay)
            guard !Task.isCancelled else { return }

            do {
                let books = try await fetchBooks(query: trimmed)
                guard !Task.isCancelled else { return }

                cache[cacheKey] = CachedResponse(books: books, date: .now)
                results = books
                isLoading = false
                prefetchCovers(for: books)
            } catch is CancellationError {
                // Silently ignore cancellation.
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }

    // MARK: - ISBN Search

    /// Standalone ISBN lookup — returns the first matching book without mutating service state.
    /// Used by BarcodeScannerSheet for individual lookups.
    static func lookupISBN(_ isbn: String) async throws -> OpenLibraryBook? {
        let cleanISBN = isbn.replacingOccurrences(of: "-", with: "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanISBN.isEmpty else { return nil }

        guard var components = URLComponents(string: "https://openlibrary.org/search.json") else {
            throw URLError(.badURL)
        }

        components.queryItems = [
            URLQueryItem(name: "isbn", value: cleanISBN),
            URLQueryItem(name: "limit", value: "1"),
            URLQueryItem(name: "fields", value: "key,title,author_name,first_publish_year,cover_i,isbn,publisher,number_of_pages_median,ratings_average,edition_count,ratings_count"),
        ]

        guard let url = components.url else {
            throw URLError(.badURL)
        }

        let (data, response) = try await URLSession.shared.data(from: url)

        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        if http.statusCode == 429 {
            throw OpenLibraryError.rateLimited
        }

        guard (200...299).contains(http.statusCode) else {
            throw OpenLibraryError.httpError(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(OpenLibrarySearchResponse.self, from: data)
        return decoded.docs.first
    }

    /// Search by ISBN directly — no debounce, no quality filter.
    func searchByISBN(_ isbn: String) {
        searchTask?.cancel()

        let cleanISBN = isbn.replacingOccurrences(of: "-", with: "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanISBN.isEmpty else { return }

        let cacheKey = "isbn:\(cleanISBN)"

        if let cached = cache[cacheKey],
           Date().timeIntervalSince(cached.date) < cacheTTL {
            results = cached.books
            isLoading = false
            errorMessage = nil
            return
        }

        isLoading = true
        errorMessage = nil

        searchTask = Task {
            do {
                let books = try await fetchBooksByISBN(cleanISBN)
                guard !Task.isCancelled else { return }

                cache[cacheKey] = CachedResponse(books: books, date: .now)
                results = books
                isLoading = false
                prefetchCovers(for: books)
            } catch is CancellationError {
                // Silently ignore
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }

    private func fetchBooksByISBN(_ isbn: String) async throws -> [OpenLibraryBook] {
        guard var components = URLComponents(string: "https://openlibrary.org/search.json") else {
            throw URLError(.badURL)
        }

        components.queryItems = [
            URLQueryItem(name: "isbn", value: isbn),
            URLQueryItem(name: "limit", value: "5"),
            URLQueryItem(name: "fields", value: "key,title,author_name,first_publish_year,cover_i,isbn,publisher,number_of_pages_median,ratings_average,edition_count,ratings_count"),
        ]

        guard let url = components.url else {
            throw URLError(.badURL)
        }

        let (data, response) = try await session.data(from: url)

        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        if http.statusCode == 429 {
            throw OpenLibraryError.rateLimited
        }

        guard (200...299).contains(http.statusCode) else {
            throw OpenLibraryError.httpError(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(OpenLibrarySearchResponse.self, from: data)
        return decoded.docs
    }

    // MARK: - Trending

    /// Load daily and weekly trending books. Safe to call multiple times — skips
    /// if data is already loaded or a fetch is in flight.
    func loadTrending() {
        guard trendingWeekly.isEmpty, !isTrendingLoading else { return }
        isTrendingLoading = true

        Task {
            trendingWeekly = await fetchTrending(period: "weekly")
            isTrendingLoading = false
            prefetchCovers(for: trendingWeekly)
        }
    }

    private func fetchTrending(period: String) async -> [OpenLibraryBook] {
        let cacheKey = "__trending_\(period)"
        if let cached = cache[cacheKey],
           Date().timeIntervalSince(cached.date) < cacheTTL {
            return cached.books
        }

        guard var components = URLComponents(string: "https://openlibrary.org/trending/\(period).json") else {
            return []
        }

        components.queryItems = [
            URLQueryItem(name: "limit", value: "20"),
            URLQueryItem(name: "fields", value: "key,title,author_name,first_publish_year,cover_i,isbn,publisher,number_of_pages_median,ratings_average,edition_count,ratings_count"),
        ]

        guard let url = components.url else { return [] }

        do {
            let (data, _) = try await session.data(from: url)
            let decoded = try JSONDecoder().decode(OpenLibraryTrendingResponse.self, from: data)
            cache[cacheKey] = CachedResponse(books: decoded.works, date: .now)
            return decoded.works
        } catch {
            return []
        }
    }

    // MARK: - New Releases

    func loadNewReleases() {
        guard newReleases.isEmpty, !isNewReleasesLoading else { return }
        isNewReleasesLoading = true

        Task {
            newReleases = await fetchNewReleases()
            isNewReleasesLoading = false
            prefetchCovers(for: newReleases)
        }
    }

    private func fetchNewReleases() async -> [OpenLibraryBook] {
        let cacheKey = "__new_releases"
        if let cached = cache[cacheKey],
           Date().timeIntervalSince(cached.date) < cacheTTL {
            return cached.books
        }

        let currentYear = Calendar.current.component(.year, from: Date())

        guard var components = URLComponents(string: "https://openlibrary.org/search.json") else {
            return []
        }

        components.queryItems = [
            URLQueryItem(name: "q", value: "first_publish_year:[\(currentYear - 1) TO \(currentYear)]"),
            URLQueryItem(name: "sort", value: "rating"),
            URLQueryItem(name: "limit", value: "30"),
            URLQueryItem(name: "fields", value: "key,title,author_name,first_publish_year,cover_i,isbn,publisher,number_of_pages_median,ratings_average,edition_count,ratings_count"),
        ]

        guard let url = components.url else { return [] }

        do {
            let (data, _) = try await session.data(from: url)
            let decoded = try JSONDecoder().decode(OpenLibrarySearchResponse.self, from: data)
            let books = SearchResultFilter.filter(decoded.docs)
            cache[cacheKey] = CachedResponse(books: books, date: .now)
            return books
        } catch {
            return []
        }
    }

    // MARK: - Genres

    func fetchSubject(_ subject: String) async -> [OpenLibraryBook] {
        let cacheKey = "__subject_\(subject)"
        if let cached = cache[cacheKey],
           Date().timeIntervalSince(cached.date) < cacheTTL {
            return cached.books
        }

        // Use the search API with a subject filter to get full metadata
        let queryTerm = subject.replacingOccurrences(of: "_", with: " ")
        guard var components = URLComponents(string: "https://openlibrary.org/search.json") else {
            return []
        }

        components.queryItems = [
            URLQueryItem(name: "q", value: "subject:\(queryTerm)"),
            URLQueryItem(name: "sort", value: "rating"),
            URLQueryItem(name: "limit", value: "20"),
            URLQueryItem(name: "fields", value: "key,title,author_name,first_publish_year,cover_i,isbn,publisher,number_of_pages_median,ratings_average,edition_count,ratings_count"),
        ]

        guard let url = components.url else { return [] }

        do {
            let (data, _) = try await session.data(from: url)
            let decoded = try JSONDecoder().decode(OpenLibrarySearchResponse.self, from: data)
            let books = SearchResultFilter.filter(decoded.docs)
            cache[cacheKey] = CachedResponse(books: books, date: .now)
            return books
        } catch {
            return []
        }
    }

    // MARK: - Cover Prefetching

    /// Warm the shared ImageCache with medium cover images for the first visible results.
    private func prefetchCovers(for books: [OpenLibraryBook]) {
        for book in books.prefix(10) {
            guard let url = book.coverURL(size: .medium) else { continue }
            Task.detached(priority: .low) {
                _ = await ImageCache.shared.image(for: url)
            }
        }
    }

    private func fetchBooks(query: String) async throws -> [OpenLibraryBook] {
        guard var components = URLComponents(string: "https://openlibrary.org/search.json") else {
            throw URLError(.badURL)
        }

        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "30"),
            URLQueryItem(name: "fields", value: "key,title,author_name,first_publish_year,cover_i,isbn,publisher,number_of_pages_median,ratings_average,edition_count,ratings_count"),
        ]

        guard let url = components.url else {
            throw URLError(.badURL)
        }

        let (data, response) = try await session.data(from: url)

        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        // Handle rate-limiting (HTTP 429).
        if http.statusCode == 429 {
            throw OpenLibraryError.rateLimited
        }

        guard (200...299).contains(http.statusCode) else {
            throw OpenLibraryError.httpError(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(OpenLibrarySearchResponse.self, from: data)
        return SearchResultFilter.filter(decoded.docs)
    }
}

// MARK: - Errors

enum OpenLibraryError: LocalizedError {
    case rateLimited
    case httpError(Int)

    var errorDescription: String? {
        switch self {
        case .rateLimited:
            return "OpenLibrary rate limit reached. Please try again in a moment."
        case .httpError(let code):
            return "Server returned status \(code)."
        }
    }
}
