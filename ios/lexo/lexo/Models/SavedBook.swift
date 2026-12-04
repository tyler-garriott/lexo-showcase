//
//  SavedBook.swift
//  lexo
//

import Foundation

enum ReadingStatus: String, Codable, CaseIterable {
    case none     = "None"
    case reading  = "Currently Reading"
    case readlist = "Readlist"
    case read     = "Read"
    case dnf      = "Did Not Finish"

    /// The shelf statuses (excludes `.none`).
    static let shelves: [ReadingStatus] = [.reading, .readlist, .read, .dnf]

    var label: String { rawValue }

    var displayName: String { rawValue }

    var icon: String {
        switch self {
        case .none:     return "minus.circle"
        case .reading:  return "book.fill"
        case .readlist: return "bookmark.fill"
        case .read:     return "checkmark.circle.fill"
        case .dnf:      return "xmark.circle.fill"
        }
    }

    /// Lowercase value matching the `shelf_books.reading_status` DB constraint.
    var databaseValue: String {
        switch self {
        case .none:     return "readlist"
        case .reading:  return "reading"
        case .readlist: return "readlist"
        case .read:     return "read"
        case .dnf:      return "dnf"
        }
    }

    /// Initialize from a database reading_status string.
    static func fromDatabase(_ value: String) -> ReadingStatus {
        switch value {
        case "reading":  return .reading
        case "readlist": return .readlist
        case "read":     return .read
        case "dnf":      return .dnf
        default:         return .readlist
        }
    }
}

struct SavedBook: Identifiable, Hashable {
    var id: String { openLibraryKey }

    var openLibraryKey: String

    var title: String
    var author: String
    var allAuthors: String
    var firstPublishYear: Int?
    var coverID: Int?
    var isbn: String?
    var publisher: String?
    var numberOfPages: Int?
    var ratingsAverage: Double?

    var statusRaw: String
    var dateAdded: Date

    var currentPage: Int?
    var startedAt: Date?
    var finishedAt: Date?
    var lastReadAt: Date?
    var readNumber: Int?

    var percentRead: Double {
        guard let currentPage, let numberOfPages, numberOfPages > 0 else { return 0 }
        return min(max(Double(currentPage) / Double(numberOfPages), 0), 1)
    }

    var status: ReadingStatus {
        get { ReadingStatus(rawValue: statusRaw) ?? .readlist }
        set { statusRaw = newValue.rawValue }
    }

    init(from book: OpenLibraryBook, status: ReadingStatus) {
        self.openLibraryKey = book.key
        self.title = book.title
        self.author = book.author
        self.allAuthors = book.authorsDisplay
        self.firstPublishYear = book.firstPublishYear
        self.coverID = book.coverI
        self.isbn = book.isbn?.first
        self.publisher = book.publisher?.first
        self.numberOfPages = book.numberOfPagesMedian
        self.ratingsAverage = book.ratingsAverage
        self.statusRaw = status.rawValue
        self.dateAdded = Date()
        self.currentPage = nil
        self.startedAt = nil
        self.finishedAt = nil
        self.lastReadAt = nil
        self.readNumber = nil
    }

    /// Initialize from Supabase shelf_books + books join data.
    init(from shelfBook: DatabaseShelfBook) {
        let details = shelfBook.books
        self.openLibraryKey = details.workKey ?? ""
        self.title = details.title
        self.author = details.author ?? "Unknown Author"
        self.allAuthors = details.author ?? "Unknown Author"
        self.firstPublishYear = details.firstPublishYear
        self.coverID = CoverURLHelper.extractCoverID(from: details.primaryCoverURL)
        self.isbn = details.isbn10?.first ?? details.isbn13?.first
        self.publisher = details.publisher
        self.numberOfPages = shelfBook.numberOfPages ?? details.numberOfPages
        self.ratingsAverage = details.averageRating
        self.statusRaw = shelfBook.status.rawValue
        self.dateAdded = shelfBook.addedAt ?? Date()
        self.currentPage = shelfBook.currentPage
        self.startedAt = shelfBook.startedAt
        self.finishedAt = shelfBook.finishedAt
        self.lastReadAt = shelfBook.lastReadAt
        self.readNumber = shelfBook.readNumber
    }

    /// Initialize from a DatabaseBook (e.g. for custom list display where the book may not be shelved).
    init(from dbBook: DatabaseBook, status: ReadingStatus = .none) {
        self.openLibraryKey = dbBook.workKey ?? ""
        self.title = dbBook.title
        self.author = dbBook.author ?? "Unknown Author"
        self.allAuthors = dbBook.author ?? "Unknown Author"
        self.firstPublishYear = dbBook.firstPublishYear
        self.coverID = CoverURLHelper.extractCoverID(from: dbBook.primaryCoverURL)
        self.isbn = dbBook.isbn10?.first ?? dbBook.isbn13?.first
        self.publisher = dbBook.publisher
        self.numberOfPages = dbBook.numberOfPages
        self.ratingsAverage = dbBook.averageRating
        self.statusRaw = status.rawValue
        self.dateAdded = Date()
        self.currentPage = nil
        self.startedAt = nil
        self.finishedAt = nil
        self.lastReadAt = nil
        self.readNumber = nil
    }

    /// Convert back to an OpenLibraryBook for use with BookDetailView.
    var asOpenLibraryBook: OpenLibraryBook {
        OpenLibraryBook(
            key: openLibraryKey,
            title: title,
            authorName: allAuthors.components(separatedBy: ", "),
            firstPublishYear: firstPublishYear,
            coverI: coverID,
            isbn: isbn.map { [$0] },
            publisher: publisher.map { [$0] },
            numberOfPagesMedian: numberOfPages,
            ratingsAverage: ratingsAverage
        )
    }

    func coverURL(size: CoverSize = .medium) -> URL? {
        guard let coverID else { return nil }
        return CoverURLHelper.url(for: coverID, size: size)
    }
}
