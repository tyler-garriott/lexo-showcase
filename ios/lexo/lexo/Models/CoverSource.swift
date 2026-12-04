//
//  CoverSource.swift
//  lexo
//
//  Describes the source of a book cover image for use with BookCoverView.
//

import SwiftUI

/// The source of a book cover image.
enum CoverSource {
    /// An OpenLibrary cover ID. BookCoverView builds the URL
    /// via CoverURLHelper for the requested CoverSize.
    case id(Int)

    /// A fully-formed URL (e.g. from Supabase database).
    case url(URL)

    /// A pre-loaded SwiftUI Image (e.g. from a reading session).
    case image(Image)

    /// Attempt to create a CoverSource from an OpenLibrary cover URL string.
    /// Tries to extract the cover ID first (enables progressive loading),
    /// falls back to raw URL.
    static func from(urlString: String?) -> CoverSource? {
        guard let urlString else { return nil }
        if let coverID = CoverURLHelper.extractCoverID(from: urlString) {
            return .id(coverID)
        }
        if let url = URL(string: urlString) {
            return .url(url)
        }
        return nil
    }
}
