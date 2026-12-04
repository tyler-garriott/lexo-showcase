//
//  OpenLibraryBook.swift
//  lexo
//
//  Model for books returned from the OpenLibrary Search API.
//
// Depends on CoverURLHelper.swift for CoverSize and CoverURLHelper definitions.

import Foundation

struct OpenLibrarySearchResponse: Decodable {
    let numFound: Int
    let docs: [OpenLibraryBook]
}

struct OpenLibraryBook: Identifiable, Decodable, Hashable {
    let key: String
    let title: String
    let authorName: [String]?
    let firstPublishYear: Int?
    let coverI: Int?
    let isbn: [String]?
    let publisher: [String]?
    let numberOfPagesMedian: Int?
    let ratingsAverage: Double?
    let editionCount: Int?
    let ratingsCount: Int?

    var id: String { key }

    /// Primary author display string.
    var author: String {
        authorName?.first ?? "Unknown Author"
    }

    /// All authors joined by comma.
    var authorsDisplay: String {
        guard let names = authorName, !names.isEmpty else { return "Unknown Author" }
        return names.joined(separator: ", ")
    }

    /// Cover image URL at the requested size.
    func coverURL(size: CoverSize = .medium) -> URL? {
        guard let coverId = coverI else { return nil }
        return CoverURLHelper.url(for: coverId, size: size)
    }

    /// Construct from stored fields (used to convert SavedBook back).
    init(
        key: String,
        title: String,
        authorName: [String]?,
        firstPublishYear: Int?,
        coverI: Int?,
        isbn: [String]?,
        publisher: [String]?,
        numberOfPagesMedian: Int?,
        ratingsAverage: Double?,
        editionCount: Int? = nil,
        ratingsCount: Int? = nil
    ) {
        self.key = key
        self.title = title
        self.authorName = authorName
        self.firstPublishYear = firstPublishYear
        self.coverI = coverI
        self.isbn = isbn
        self.publisher = publisher
        self.numberOfPagesMedian = numberOfPagesMedian
        self.ratingsAverage = ratingsAverage
        self.editionCount = editionCount
        self.ratingsCount = ratingsCount
    }

    enum CodingKeys: String, CodingKey {
        case key
        case title
        case authorName = "author_name"
        case firstPublishYear = "first_publish_year"
        case coverI = "cover_i"
        case isbn
        case publisher
        case numberOfPagesMedian = "number_of_pages_median"
        case ratingsAverage = "ratings_average"
        case editionCount = "edition_count"
        case ratingsCount = "ratings_count"
    }
}
