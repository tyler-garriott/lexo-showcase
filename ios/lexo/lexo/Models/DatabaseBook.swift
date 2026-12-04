//
//  DatabaseBook.swift
//  lexo
//
//  Created by Tyler Garriott on 3/18/26.
//

import Foundation

struct DatabaseBook: Codable, Identifiable {
    let id: UUID
    let title: String
    let author: String?
    let primaryCoverURL: String?
    let publishedDate: String?
    let createdAt: String?
    let updatedAt: String?
    let isbn10: [String]?
    let isbn13: [String]?
    let workKey: String?
    let reviewCount: Int?
    let averageRating: Double?
    let coverURLs: [String]?
    let publisher: String?
    let numberOfPages: Int?
    let firstPublishYear: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case author
        case primaryCoverURL = "primary_cover_url"
        case publishedDate = "published_date"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case isbn10
        case isbn13
        case workKey = "work_key"
        case reviewCount = "review_count"
        case averageRating = "average_rating"
        case coverURLs = "cover_urls"
        case publisher
        case numberOfPages = "number_of_pages"
        case firstPublishYear = "first_publish_year"
    }

    var asOpenLibraryBook: OpenLibraryBook {
        let allISBNs = (isbn10 ?? []) + (isbn13 ?? [])
        return OpenLibraryBook(
            key: workKey ?? id.uuidString,
            title: title,
            authorName: author.map { [$0] },
            firstPublishYear: firstPublishYear,
            coverI: CoverURLHelper.extractCoverID(from: primaryCoverURL),
            isbn: allISBNs.isEmpty ? nil : allISBNs,
            publisher: publisher.map { [$0] },
            numberOfPagesMedian: numberOfPages,
            ratingsAverage: averageRating
        )
    }
}
