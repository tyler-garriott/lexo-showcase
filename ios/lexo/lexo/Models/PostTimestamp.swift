//
//  PostTimestamp.swift
//  lexo
//

import Foundation

enum PostTimestamp {
    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d"
        return f
    }()

    private static let accessibleFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    static func compact(from createdAt: String?) -> String {
        guard let createdAt, !createdAt.isEmpty,
              let date = isoFormatter.date(from: createdAt) else { return "" }

        let interval = Date().timeIntervalSince(date)
        if interval < 60 { return "now" }
        if interval < 3600 { return "\(Int(interval / 60))m" }
        if interval < 86400 { return "\(Int(interval / 3600))h" }
        if interval < 604800 { return "\(Int(interval / 86400))d" }

        return dateFormatter.string(from: date)
    }

    static func accessible(from createdAt: String?) -> String {
        guard let createdAt, !createdAt.isEmpty,
              let date = isoFormatter.date(from: createdAt) else { return "" }
        return accessibleFormatter.string(from: date)
    }
}

enum PostDisplayName {
    static func name(for post: SupabasePostService.FeedPost) -> String {
        if let name = post.profile?.displayName, !name.isEmpty { return name }
        if let username = post.profile?.username, !username.isEmpty { return username }
        return "Unknown User"
    }

    static func initial(for post: SupabasePostService.FeedPost) -> String {
        String(name(for: post).prefix(1)).uppercased()
    }
}
