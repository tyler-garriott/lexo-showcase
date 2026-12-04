//
//  BookRow.swift
//  lexo
//
//  Reusable book row used in search results and saved book lists.
//

import SwiftUI

struct BookRow: View {
    let title: String
    let author: String
    let year: Int?
    let coverID: Int?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            BookCoverView(
                source: coverID.map { .id($0) },
                title: title,
                author: author,
                size: .medium,
                width: 56,
                maxHeight: 84
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(2)

                Text(author)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if let year {
                    Text(String(year))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 2)
        }
        .padding(.vertical, 4)
    }
}
