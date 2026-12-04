//
//  ListState.swift
//  lexo
//
//  Created by Tyler Garriott on 3/16/26.
//

import Foundation

struct ListState: Codable, Hashable {
    let bookID: String
    var customListIDs: Set<UUID>

    init(
        bookID: String,
        customListIDs: Set<UUID> = []
    ) {
        self.bookID = bookID
        self.customListIDs = customListIDs
    }
}
