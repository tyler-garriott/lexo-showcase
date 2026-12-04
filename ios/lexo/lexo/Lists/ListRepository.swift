//
//  ListRepository.swift
//  lexo
//
//  Created by Tyler Garriott on 3/16/26.
//

import Foundation

protocol ListRepository {
    // Custom lists
    func fetchCustomLists() async throws -> [UserList]
    func createCustomList(name: String) async throws -> UserList
    func renameCustomList(id: UUID, newName: String) async throws
    func deleteCustomList(id: UUID) async throws

    // Per-book list state
    func fetchBookIDs(in listID: UUID) async throws -> [String]
    func fetchState(for bookID: String) async throws -> ListState
    func setCustomListMembership(bookID: String, listID: UUID, isMember: Bool) async throws
}

enum ListRepositoryError: LocalizedError {
    case invalidName
    case duplicateName
    case reservedName
    case listNotFound

    var errorDescription: String? {
        switch self {
        case .invalidName:
            return "Please enter a valid list name."
        case .duplicateName:
            return "A list with that name already exists."
        case .reservedName:
            return "That name is reserved for a system list."
        case .listNotFound:
            return "The selected list could not be found."
        }
    }
}
