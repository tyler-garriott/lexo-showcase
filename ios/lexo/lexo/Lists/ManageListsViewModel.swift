//
//  ManageListsViewModel.swift
//  lexo
//
//  Created by Tyler Garriott on 3/16/26.
//

import Foundation

@MainActor
@Observable
final class ManageListsViewModel {
    var customLists: [UserList] = []
    var listState: ListState
    var newListName: String = ""
    var errorMessage: String?

    private var repository: ListRepository
    private let bookService = SupabaseBookService()
    private let openLibraryBook: OpenLibraryBook?
    let bookID: String

    init(bookID: String, repository: ListRepository, openLibraryBook: OpenLibraryBook? = nil) {
        self.bookID = bookID
        self.repository = repository
        self.openLibraryBook = openLibraryBook
        self.listState = ListState(bookID: bookID)
    }

    func updateRepository(_ repo: ListRepository) {
        self.repository = repo
    }

    func load() async {
        do {
            async let lists = repository.fetchCustomLists()
            async let state = repository.fetchState(for: bookID)

            self.customLists = try await lists
            self.listState = try await state
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func toggleCustomList(_ listID: UUID) async {
        let isCurrentlyInList = listState.customListIDs.contains(listID)

        do {
            // Ensure the book exists in the DB before modifying list membership
            if !isCurrentlyInList {
                try await materializeBookIfNeeded()
            }

            try await repository.setCustomListMembership(
                bookID: bookID,
                listID: listID,
                isMember: !isCurrentlyInList
            )

            if isCurrentlyInList {
                listState.customListIDs.remove(listID)
            } else {
                listState.customListIDs.insert(listID)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createListAndAddCurrentBook() async {
        do {
            let newList = try await repository.createCustomList(name: newListName)
            customLists = try await repository.fetchCustomLists()

            // Ensure the book exists in the DB before adding to the new list
            try await materializeBookIfNeeded()

            try await repository.setCustomListMembership(
                bookID: bookID,
                listID: newList.id,
                isMember: true
            )

            listState.customListIDs.insert(newList.id)
            newListName = ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func materializeBookIfNeeded() async throws {
        guard let openLibraryBook else { return }
        _ = try await bookService.materializeBookIfNeeded(from: openLibraryBook)
    }
}
