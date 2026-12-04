//
//  SearchView.swift
//  lexo
//
//  Created by Gavin Picard on 2/9/26.
//

import SwiftUI
import Auth

enum SearchScope: Hashable {
    case books
    case people
}

struct SearchView: View {
    @State private var query = ""
    @State private var scope: SearchScope = .books
    @State private var bookService = OpenLibraryService()
    @State private var profileService = ProfileSearchService()
    @State private var showingScanner = false
    @Environment(LibraryViewModel.self) private var libraryViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var tabSelection: TabSelection

    var body: some View {
        NavigationStack {
            Group {
                switch scope {
                case .books:
                    bookContent
                case .people:
                    profileContent
                }
            }
            .background(.backgroundPrimary)
            .navigationTitle("Search")
            .toolbarTitleDisplayMode(.inlineLarge)
            .background(Color.backgroundPrimary.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingScanner = true
                    } label: {
                        Image(systemName: "barcode.viewfinder")
                    }
                    .tint(.textPrimary)
                }
            }
        }
        .searchable(text: $query, prompt: scope == .books ? "Search books…" : "Search people…")
        .searchScopes($scope) {
            Text("Books").tag(SearchScope.books)
            Text("People").tag(SearchScope.people)
        }
        .onChange(of: query) { _, newValue in
            triggerSearch(newValue)
        }
        .onChange(of: scope) { _, _ in
            triggerSearch(query)
        }
        .fullScreenCover(isPresented: $showingScanner) {
            BarcodeScannerView()
        }
    }

    private func triggerSearch(_ text: String) {
        switch scope {
        case .books:
            bookService.search(query: text)
        case .people:
            profileService.search(query: text)
        }
    }

    // MARK: - Book Content

    @ViewBuilder
    private var bookContent: some View {
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            discoverContent
        } else if bookService.isLoading && bookService.results.isEmpty {
            loadingView
        } else if let error = bookService.errorMessage {
            bookErrorView(error)
        } else if bookService.results.isEmpty {
            ContentUnavailableView(
                "No Results",
                systemImage: "book.closed",
                description: Text("Try a different search term.")
            )
        } else {
            bookResultsList
        }
    }

    // MARK: - Discover (empty state)

    private var discoverContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                // Trending This Week
                if bookService.isTrendingLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else if !bookService.trendingWeekly.isEmpty {
                    trendingSection(title: "Trending This Week", books: bookService.trendingWeekly)
                }

                // New Releases
                if bookService.isNewReleasesLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 100)
                } else if !bookService.newReleases.isEmpty {
                    newReleasesSection
                }

                // Browse Genres
                genreCardsSection
            }
            .padding(.vertical, 16)
        }
        .task { bookService.loadTrending() }
        .task { bookService.loadNewReleases() }
    }

    // MARK: - Trending Row

    private func trendingSection(title: String, books: [OpenLibraryBook]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(books) { book in
                        NavigationLink {
                            BookDetailView(book: book)
                        } label: {
                            coverCard(book: book)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - New Releases

    private var newReleasesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Releases")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(bookService.newReleases) { book in
                        NavigationLink {
                            BookDetailView(book: book)
                        } label: {
                            newReleaseCard(book: book)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func newReleaseCard(book: OpenLibraryBook) -> some View {
        HStack(spacing: 12) {
            BookCoverView(
                source: book.coverI.map { .id($0) },
                title: book.title,
                author: book.author,
                size: .medium,
                width: 72,
                maxHeight: 108,
                showOverlay: true,
                showShadow: false
            )

            VStack(alignment: .leading, spacing: 4) {
                if let year = book.firstPublishYear {
                    Text(String(year))
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.accent)
                        .tracking(0.5)
                }

                Text(book.title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(.primary)

                Text(book.authorsDisplay)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if let rating = book.ratingsAverage {
                    HStack(spacing: 3) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.yellow)
                        Text(String(format: "%.1f", rating))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .frame(width: 240)
        .padding(12)
        .background(Color(.backgroundSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Genre Cards

    private var genreCardsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Browse Genres")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                let rows = [
                    GridItem(.fixed(100), spacing: 10),
                    GridItem(.fixed(100), spacing: 10)
                ]

                LazyHGrid(rows: rows, spacing: 10) {
                    ForEach(OpenLibraryService.genres, id: \.id) { genre in
                        NavigationLink {
                            GenreDetailView(genreID: genre.id, genreTitle: genre.title, genreIcon: genre.icon)
                        } label: {
                            genreCard(id: genre.id, title: genre.title, icon: genre.icon)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func genreCard(id: String, title: String, icon: String) -> some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: Self.genreGradient(for: id),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))

                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(12)
        }
        .frame(width: 140, height: 100)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private static func genreGradient(for genreID: String) -> [Color] {
        switch genreID {
        case "science_fiction":    return [Color(red: 0.15, green: 0.15, blue: 0.35), Color(red: 0.25, green: 0.20, blue: 0.55)]
        case "fantasy":            return [Color(red: 0.20, green: 0.15, blue: 0.40), Color(red: 0.35, green: 0.22, blue: 0.55)]
        case "mystery":            return [Color(red: 0.12, green: 0.12, blue: 0.18), Color(red: 0.22, green: 0.20, blue: 0.30)]
        case "romance":            return [Color(red: 0.50, green: 0.18, blue: 0.22), Color(red: 0.65, green: 0.25, blue: 0.30)]
        case "historical_fiction": return [Color(red: 0.35, green: 0.25, blue: 0.15), Color(red: 0.50, green: 0.35, blue: 0.20)]
        case "horror":             return [Color(red: 0.10, green: 0.08, blue: 0.08), Color(red: 0.25, green: 0.10, blue: 0.10)]
        case "biography":          return [Color(red: 0.18, green: 0.28, blue: 0.22), Color(red: 0.25, green: 0.38, blue: 0.30)]
        case "self-help":          return [Color(red: 0.40, green: 0.35, blue: 0.15), Color(red: 0.55, green: 0.48, blue: 0.20)]
        case "poetry":             return [Color(red: 0.22, green: 0.28, blue: 0.35), Color(red: 0.30, green: 0.38, blue: 0.48)]
        case "philosophy":         return [Color(red: 0.20, green: 0.22, blue: 0.28), Color(red: 0.30, green: 0.32, blue: 0.40)]
        default:                   return [Color(red: 0.20, green: 0.20, blue: 0.20), Color(red: 0.35, green: 0.35, blue: 0.35)]
        }
    }

    // MARK: - Shared Components

    private func coverCard(book: OpenLibraryBook) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            BookCoverView(
                source: book.coverI.map { .id($0) },
                title: book.title,
                author: book.author,
                size: .large,
                width: 120,
                maxHeight: 170,
                alignment: .bottomLeading
            )

            Text(book.title)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Text(book.author)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 120)
    }

    private func bookErrorView(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Something Went Wrong", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Retry") {
                bookService.search(query: query)
            }
        }
    }

    private var bookResultsList: some View {
        List(bookService.results) { book in
            NavigationLink {
                BookDetailView(book: book)
            } label: {
                BookSearchRow(book: book, savedBook: libraryViewModel.savedBook(for: book.key))
            }
            .listRowBackground(Color.clear)
            .contextMenu {
                searchContextMenu(for: book)
            }
            .swipeActions(edge: .trailing) {
                Button {
                    addToReadlist(book)
                } label: {
                    Label("Readlist", systemImage: "bookmark.fill")
                }
                .tint(.accent)
            }
        }
        .scrollContentBackground(.hidden)
        .overlay(alignment: .top) {
            if bookService.isLoading {
                ProgressView()
                    .padding(8)
            }
        }
    }

    @ViewBuilder
    private func searchContextMenu(for book: OpenLibraryBook) -> some View {
        let saved = libraryViewModel.savedBook(for: book.key)

        ForEach(ReadingStatus.shelves, id: \.self) { targetStatus in
            if targetStatus != saved?.status {
                Button {
                    Task { try? await libraryViewModel.setShelf(book, status: targetStatus) }
                } label: {
                    Label(targetStatus == .reading ? "Reading" : targetStatus.label, systemImage: targetStatus.icon)
                }
            }
        }

        if saved != nil {
            Divider()

            Button(role: .destructive) {
                Task { try? await libraryViewModel.removeFromShelf(bookKey: book.key) }
            } label: {
                Label("Remove from Library", systemImage: "trash")
            }
        }
    }

    // MARK: - Profile Content

    @ViewBuilder
    private var profileContent: some View {
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ContentUnavailableView(
                "Search for People",
                systemImage: "person.2",
                description: Text("Find people by username or display name.")
            )
        } else if profileService.isLoading && profileService.results.isEmpty {
            loadingView
        } else if let error = profileService.errorMessage {
            ContentUnavailableView {
                Label("Something Went Wrong", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Retry") {
                    profileService.search(query: query)
                }
            }
        } else if profileService.results.isEmpty {
            ContentUnavailableView(
                "No Results",
                systemImage: "person.slash",
                description: Text("Try a different search term.")
            )
        } else {
            profileResultsList
        }
    }

//    private var profileResultsList: some View {
//        List(profileService.results) { profile in
//            NavigationLink {
//                // Navigate to the profile — for now a placeholder detail
//                ProfileDetailView(profile: profile)
//            } label: {
//                ProfileSearchRow(profile: profile)
//            }
//        }
//        .scrollContentBackground(.hidden)
//        .overlay(alignment: .top) {
//            if profileService.isLoading {
//                ProgressView()
//                    .padding(8)
//            }
//        }
//    }
    //ch 3/31-------------------
    private var profileResultsList: some View {
        List(profileService.results) { profile in
            if authViewModel.user?.id == profile.id {
                Button {
                    tabSelection.selectedTab = "Profile"
                } label: {
                    ProfileSearchRow(profile: profile)
                }
                .listRowBackground(Color.clear)
            } else {
                NavigationLink {
                    ProfileDetailView(profile: profile)
                } label: {
                    ProfileSearchRow(profile: profile)
                }
                .listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
        .overlay(alignment: .top) {
            if profileService.isLoading {
                ProgressView()
                    .padding(8)
            }
        }
    }
    //--------------------------------

    // MARK: - Shared

    private var loadingView: some View {
        VStack {
            Spacer()
            ProgressView("Searching…")
                .tint(.accent)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func addToReadlist(_ book: OpenLibraryBook) {
        guard libraryViewModel.savedBook(for: book.key) == nil else { return }
        Task {
            try? await libraryViewModel.setShelf(book, status: .readlist)
        }
    }
}

// MARK: - Book Search Row

private struct BookSearchRow: View {
    let book: OpenLibraryBook
    let savedBook: SavedBook?

    var body: some View {
        HStack {
            BookRow(
                title: book.title,
                author: book.authorsDisplay,
                year: book.firstPublishYear,
                coverID: book.coverI
            )

            if let savedBook {
                Spacer()
                Image(systemName: savedBook.status.icon)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Profile Search Row

struct ProfileSearchRow: View {
    let profile: DatabaseProfile

    var body: some View {
        HStack(spacing: 12) {
            // Avatar
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(red: 0.6, green: 0.5, blue: 0.8))
                .frame(width: 44, height: 44)
                .overlay(
                    Text(profile.username.prefix(1).uppercased())
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(profile.displayName ?? profile.username)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)

                Text("@\(profile.username)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()
            
            // xcode was yelling at me so I updated this a little to not use + - Tyler
            HStack(spacing: 0) {
                Text("\(profile.followerCount)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(" followers")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    SearchView()
        .environment(LibraryViewModel())
}
