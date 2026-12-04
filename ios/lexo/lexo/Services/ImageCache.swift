//
//  ImageCache.swift
//  lexo
//

import UIKit

actor ImageCache {
    static let shared = ImageCache()

    // NSCache is thread-safe, so accessing it from nonisolated context is safe
    nonisolated(unsafe) private let cache = NSCache<NSURL, UIImage>()
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    private init() {
        cache.countLimit = 200
    }

    /// Returns a cached image immediately if available (non-async).
    /// Call from main thread before `.task` fires to avoid flash.
    nonisolated func cachedImage(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    /// Pre-fetches the small OpenLibrary cover for a given cover ID.
    /// Call this early so the small image is cached before a reading session starts.
    @MainActor
    func prefetchSmallCover(for coverID: Int) async {
        guard let url = CoverURLHelper.url(for: coverID, size: .small) else { return }
        _ = await image(for: url)
    }

    /// Loads an image from cache or network. Deduplicates in-flight requests.
    func image(for url: URL) async -> UIImage? {
        // Check cache first
        if let cached = cache.object(forKey: url as NSURL) {
            return cached
        }

        // Join an existing in-flight request if one exists
        if let existing = inFlight[url] {
            return await existing.value
        }

        // Start a new fetch
        let task = Task<UIImage?, Never> {
            do {
                let (data, _) = try await session.data(from: url)
                guard let image = UIImage(data: data) else { return nil }
                cache.setObject(image, forKey: url as NSURL)
                return image
            } catch {
                return nil
            }
        }

        inFlight[url] = task
        let result = await task.value
        inFlight.removeValue(forKey: url)
        return result
    }
}
