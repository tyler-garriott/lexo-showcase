//
//  BookListView.swift
//  lexo
//
//  Displays saved books for a given reading status.
//

import SwiftUI

struct BookListView: View {
    let status: ReadingStatus
    @Environment(LibraryViewModel.self) private var libraryViewModel

    private var books: [SavedBook] {
        switch status {
        case .reading:  return libraryViewModel.currentlyReading
        case .readlist: return libraryViewModel.readlistBooks
        case .read:     return libraryViewModel.readBooks
        case .dnf:      return libraryViewModel.dnfBooks
        case .none:     return []
        }
    }

    var body: some View {
        Group {
            if books.isEmpty {
                ContentUnavailableView(
                    "No Books",
                    systemImage: "book.closed",
                    description: Text("Books you add to \(status.label) will appear here.")
                )
            } else {
                List {
                    ForEach(books) { book in
                        NavigationLink {
                            BookDetailView(book: book.asOpenLibraryBook)
                        } label: {
                            savedBookRow(book)
                        }
                        .listRowBackground(Color.clear)
                        .contextMenu {
                            shelfContextMenu(for: book)
                        }
                    }
                    .onDelete(perform: deleteBooks)
                }
                .scrollContentBackground(.hidden)
            }
        }
        .background(.backgroundPrimary)
        .navigationTitle(status.label)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func savedBookRow(_ book: SavedBook) -> some View {
        BookRow(
            title: book.title,
            author: book.author,
            year: book.firstPublishYear,
            coverID: book.coverID
        )
    }

    @ViewBuilder
    private func shelfContextMenu(for book: SavedBook) -> some View {
        // Offer all shelves except the current one
        ForEach(ReadingStatus.shelves.filter { $0 != status }, id: \.self) { targetStatus in
            Button {
                Task {
                    try? await libraryViewModel.setShelf(book.asOpenLibraryBook, status: targetStatus)
                }
            } label: {
                Label(targetStatus == .reading ? "Reading" : targetStatus.label, systemImage: targetStatus.icon)
            }
        }

        Divider()

        Button(role: .destructive) {
            Task {
                try? await libraryViewModel.removeFromShelf(bookKey: book.openLibraryKey)
            }
        } label: {
            Label("Remove from Library", systemImage: "trash")
        }
    }

    private func deleteBooks(at offsets: IndexSet) {
        for index in offsets {
            let book = books[index]
            Task {
                try? await libraryViewModel.removeFromShelf(bookKey: book.openLibraryKey)
            }
        }
    }
}

#Preview {
    NavigationStack {
        BookListView(status: .readlist)
    }
    .environment(LibraryViewModel())
}
