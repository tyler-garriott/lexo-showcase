//
//  ReadingSessionAttributes.swift
//  lexo
//
//  Shared ActivityAttributes used by both the main app and widget extension.
//

import Foundation
import ActivityKit

struct ReadingSessionAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var startDate: Date
        var title: String
        var author: String
        var coverFilename: String?
        var smallCoverFilename: String?
        var elapsedDuration: TimeInterval
        var isPaused: Bool
    }

    var bookID: String
}
