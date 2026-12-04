//
//  SettingsView.swift
//  lexo
//

import SwiftUI

struct SettingsView: View {
    var body: some View {
        List {
            Section("Account") {
                Label("Profile", systemImage: "person")
                Label("Notifications", systemImage: "bell")
            }

            Section("App") {
                Label("Appearance", systemImage: "paintbrush")
                Label("Privacy", systemImage: "lock")
            }

            Section("About") {
                Label("Help & Support", systemImage: "questionmark.circle")
                Label("About Lexo", systemImage: "info.circle")
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}
