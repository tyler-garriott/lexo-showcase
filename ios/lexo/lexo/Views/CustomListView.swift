//
//  CustomListView.swift
//  lexo
//

import SwiftUI

struct CustomListView: View {
    let list: UserList
    @Environment(LibraryViewModel.self) private var libraryViewModel

    @State private var listBooks: [SavedBook] = []
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if listBooks.isEmpty {
                ContentUnavailableView(
                    "No Books",
                    systemImage: "book.closed",
                    description: Text("Books you add to \(list.name) will appear here.")
                )
            } else {
                List {
                    ForEach(listBooks) { book in
                        NavigationLink {
                            BookDetailView(book: book.asOpenLibraryBook)
                        } label: {
                            BookRow(
                                title: book.title,
                                author: book.author,
                                year: book.firstPublishYear,
                                coverID: book.coverID
                            )
                        }
                        .listRowBackground(Color.clear)
                        .contextMenu {
                            listContextMenu(for: book)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                removeFromList(book)
                            } label: {
                                Label("Remove", systemImage: "minus.circle")
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
        .background(.backgroundPrimary)
        .navigationTitle(list.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadBooks()
        }
    }

    @ViewBuilder
    private func listContextMenu(for book: SavedBook) -> some View {
        let currentStatus = libraryViewModel.savedBook(for: book.openLibraryKey)?.status

        ForEach(ReadingStatus.shelves, id: \.self) { targetStatus in
            if targetStatus != currentStatus {
                Button {
                    Task {
                        try? await libraryViewModel.setShelf(book.asOpenLibraryBook, status: targetStatus)
                    }
                } label: {
                    Label(targetStatus == .reading ? "Reading" : targetStatus.label, systemImage: targetStatus.icon)
                }
            }
        }

        Divider()

        Button(role: .destructive) {
            removeFromList(book)
        } label: {
            Label("Remove from List", systemImage: "minus.circle")
        }
    }

    private func removeFromList(_ book: SavedBook) {
        Task {
            try? await libraryViewModel.repository.setCustomListMembership(
                bookID: book.openLibraryKey,
                listID: list.id,
                isMember: false
            )
            listBooks.removeAll { $0.id == book.id }
        }
    }

    private func loadBooks() async {
        do {
            guard let repo = libraryViewModel.repository as? SupabaseListRepository else {
                isLoading = false
                return
            }
            let dbBooks = try await repo.fetchBooksInList(list.id)
            listBooks = dbBooks.map { dbBook in
                // Use shelf data if the book is shelved, otherwise construct from DB book
                if let shelved = libraryViewModel.savedBook(for: dbBook.workKey ?? "") {
                    return shelved
                } else {
                    return SavedBook(from: dbBook)
                }
            }
        } catch {
            listBooks = []
        }
        isLoading = false
    }
}
