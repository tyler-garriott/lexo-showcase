//
//  NotificationsView.swift
//  lexo
//

import SwiftUI

struct NotificationsView: View {
    var body: some View {
        ContentUnavailableView(
            "No Notifications",
            systemImage: "bell",
            description: Text("You're all caught up.")
        )
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .background(.backgroundPrimary)
    }
}
