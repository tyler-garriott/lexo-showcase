//
//  CoverURLHelper.swift
//  lexo
//
//  Single source of truth for building Open Library cover image URLs.
//

import Foundation

enum CoverSize: String {
    case small = "S"
    case medium = "M"
    case large = "L"
}

enum CoverURLHelper {
    static func url(for coverID: Int, size: CoverSize = .medium) -> URL? {
        URL(string: "https://covers.openlibrary.org/b/id/\(coverID)-\(size.rawValue).jpg")
    }

    /// Extract the OpenLibrary cover ID from a cover URL like
    /// `https://covers.openlibrary.org/b/id/12345-L.jpg`
    static func extractCoverID(from urlString: String?) -> Int? {
        guard let urlString else { return nil }
        guard let range = urlString.range(of: #"/id/(\d+)-"#, options: .regularExpression),
              let match = urlString[range].split(separator: "/").last else {
            return nil
        }
        let digits = match.dropLast() // remove trailing "-"
        return Int(digits)
    }
}
