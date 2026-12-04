//
//  GenreDetailView.swift
//  lexo
//
//  Displays books for a selected genre, fetched on-demand.
//

import SwiftUI

struct GenreDetailView: View {
    let genreID: String
    let genreTitle: String
    let genreIcon: String

    @State private var bookService = OpenLibraryService()
    @State private var books: [OpenLibraryBook] = []
    @State private var isLoading = true
    @Environment(LibraryViewModel.self) private var libraryViewModel

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if books.isEmpty {
                ContentUnavailableView(
                    "No Books Found",
                    systemImage: "book.closed",
                    description: Text("Could not load books for \(genreTitle).")
                )
            } else {
                List(books) { book in
                    NavigationLink {
                        BookDetailView(book: book)
                    } label: {
                        BookRow(
                            title: book.title,
                            author: book.authorsDisplay,
                            year: book.firstPublishYear,
                            coverID: book.coverI
                        )
                    }
                    .listRowBackground(Color.clear)
                }
                .scrollContentBackground(.hidden)
            }
        }
        .background(Color(.backgroundPrimary))
        .navigationTitle(genreTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            books = await bookService.fetchSubject(genreID)
            isLoading = false
        }
    }
}
