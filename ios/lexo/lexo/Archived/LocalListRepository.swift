//
//  LocalListRepository.swift
//  lexo
//
//  Created by Tyler Garriott on 3/16/26.
//

/// I think this is the only file that needs to changed when we move lists to the database?

import Foundation

final class LocalListRepository: ListRepository {
    static let shared = LocalListRepository()

    private init() {}
    private var customLists: [UserList] = [
        UserList(name: "Favorites"),
        UserList(name: "Book Club")
    ]

    private var bookStates: [String: ListState] = [:]

    func fetchCustomLists() async throws -> [UserList] {
        customLists.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    func createCustomList(name: String) async throws -> UserList {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            throw ListRepositoryError.invalidName
        }

        guard !isReservedSystemListName(trimmed) else {
            throw ListRepositoryError.reservedName
        }

        guard !customLists.contains(where: {
            $0.name.caseInsensitiveCompare(trimmed) == .orderedSame
        }) else {
            throw ListRepositoryError.duplicateName
        }

        let list = UserList(name: trimmed)
        customLists.append(list)
        return list
    }

    func renameCustomList(id: UUID, newName: String) async throws {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            throw ListRepositoryError.invalidName
        }

        guard !isReservedSystemListName(trimmed) else {
            throw ListRepositoryError.reservedName
        }

        guard let index = customLists.firstIndex(where: { $0.id == id }) else {
            throw ListRepositoryError.listNotFound
        }

        let duplicateExists = customLists.contains {
            $0.id != id && $0.name.caseInsensitiveCompare(trimmed) == .orderedSame
        }

        guard !duplicateExists else {
            throw ListRepositoryError.duplicateName
        }

        customLists[index].name = trimmed
    }

    func deleteCustomList(id: UUID) async throws {
        guard customLists.contains(where: { $0.id == id }) else {
            throw ListRepositoryError.listNotFound
        }

        customLists.removeAll { $0.id == id }

        for key in bookStates.keys {
            bookStates[key]?.customListIDs.remove(id)
        }
    }

    func fetchBookIDs(in listID: UUID) async throws -> [String] {
        guard customLists.contains(where: { $0.id == listID }) else {
            throw ListRepositoryError.listNotFound
        }
        return bookStates
            .filter { $0.value.customListIDs.contains(listID) }
            .map(\.key)
    }

    func fetchState(for bookID: String) async throws -> ListState {
        if let existing = bookStates[bookID] {
            return existing
        }

        let newState = ListState(bookID: bookID)
        bookStates[bookID] = newState
        return newState
    }

    func setCustomListMembership(bookID: String, listID: UUID, isMember: Bool) async throws {
        guard customLists.contains(where: { $0.id == listID }) else {
            throw ListRepositoryError.listNotFound
        }

        var state = bookStates[bookID] ?? ListState(bookID: bookID)

        if isMember {
            state.customListIDs.insert(listID)
        } else {
            state.customListIDs.remove(listID)
        }

        bookStates[bookID] = state
    }

    private func isReservedSystemListName(_ name: String) -> Bool {
        let reserved = ["reading", "read", "readlist"]
        return reserved.contains(name.lowercased())
    }
}
