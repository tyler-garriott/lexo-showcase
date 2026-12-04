//
//  ContentView.swift
//  lexo
//
//  Created by Gavin Picard on 12/17/25.
//

import SwiftUI
import Auth
//cheyenne 3/31---------------
import Combine

@MainActor
final class TabSelection: ObservableObject {
    @Published var selectedTab: String = "Home"
}
//----------------------------
struct RootView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(LibraryViewModel.self) private var libraryViewModel
    @Environment(ReadingSessionManager.self) private var session
    @StateObject private var tabSelection = TabSelection()

    @State private var orphanedSession: ReadingSessionManager.PersistedSession?
    @State private var showOrphanAlert = false

    var body: some View {
        @Bindable var session = session
        Group {
            if !authViewModel.sessionChecked {
                // Loading screen while checking auth session
                ZStack {
                    Color.backgroundPrimary
                        .ignoresSafeArea()

                    VStack(spacing: 14) {
                        Image(systemName: "book.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(.accent)
                        Text("Lexo")
                            .font(.custom("AveriaSerifLibre-Bold", size: 34))
                    }
                }
            } else if authViewModel.user != nil {
                TabView(selection: $tabSelection.selectedTab) {
                    Tab ("Home", systemImage: "house.fill", value: "Home") {
                        HomeView()
                    }
                    Tab ("Library", systemImage: "book.fill", value: "Library") {
                        LibraryView()
                    }
                    Tab ("Profile", systemImage: "person.fill", value: "Profile") {
                        ProfileView()
                    }
                    Tab (value: "Search", role: .search) {
                        SearchView()
                    }
                }
                .tabBarMinimizeBehavior(session.isActive ? .onScrollDown : .never)
                .tint(.accent)
                .environmentObject(tabSelection)
                .tabViewBottomAccessory(isEnabled: session.isActive) {
                    NowReadingBar(isExpanded: $session.showFullScreen)
                        .environment(session)
                }
                .fullScreenCover(isPresented: $session.showFullScreen) {
                    ReadingSessionView()
                        .environment(session)
                        .presentationBackground(.clear)
                        .clipShape(ContainerRelativeShape())
                        .ignoresSafeArea()
                }
                .environment(session)
                .task(id: authViewModel.user?.id) {
                    if let userID = authViewModel.user?.id {
                        await libraryViewModel.loadShelf(userID: userID)
                    } else {
                        libraryViewModel.clear()
                    }
                }
                .onAppear {
                    if let persisted = session.restoreOrphanedSession() {
                        orphanedSession = persisted
                        showOrphanAlert = true
                    }
                    // Set window background to prevent black area behind keyboard
                    UIApplication.shared.connectedScenes
                        .compactMap { $0 as? UIWindowScene }
                        .flatMap { $0.windows }
                        .forEach { $0.backgroundColor = UIColor(named: "backgroundPrimary") }
                }
                .alert(
                    "Resume reading?",
                    isPresented: $showOrphanAlert
                ) {
                    Button("Resume") {
                        if let persisted = orphanedSession {
                            session.resumeFromPersisted(persisted)
                        }
                        orphanedSession = nil
                    }
                    Button("Discard") {
                        if let persisted = orphanedSession {
                            Task {
                                await session.discardOrphaned(sessionID: persisted.sessionID)
                            }
                        }
                        orphanedSession = nil
                    }
                } message: {
                    if let persisted = orphanedSession {
                        Text("You were reading \"\(persisted.bookTitle)\" — would you like to pick up where you left off?")
                    }
                }
            } else {
                OnboardingView()
            }
        }
    }
}

#Preview {
    RootView()
        .environmentObject(AuthViewModel())
        .environment(LibraryViewModel())
        .environment(ReadingSessionManager())
}
