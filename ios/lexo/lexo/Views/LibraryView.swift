//
//  LibraryView.swift
//  lexo
//
//  Created by Gavin Picard on 2/9/26.
//

import SwiftUI
import Auth

struct LibraryView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(LibraryViewModel.self) private var libraryViewModel

    /// Cached cover sources for custom lists, keyed by list ID.
    @State private var customListCovers: [UUID: [CoverSource]] = [:]

    /// Section collapsed states.
    @State private var isReadingCollapsed = false
    @State private var isShelvesCollapsed = false
    @State private var isListsCollapsed = false

    /// New list creation.
    @State private var showingNewListAlert = false
    @State private var newListName = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                if libraryViewModel.isLoading && libraryViewModel.shelfBooks.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else {
                    VStack(spacing: 24) {
                        // MARK: - Currently Reading Carousel
                        currentlyReadingCarousel

                        // MARK: - Shelves
                        shelvesSection

                        // MARK: - Custom Lists
                        customListsSection
                    }
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle("Library")
            .toolbarTitleDisplayMode(.inlineLarge)
            .background(.backgroundPrimary)
            .task(id: libraryViewModel.customLists.map(\.id)) {
                await loadCustomListCovers()
            }
            .alert("New List", isPresented: $showingNewListAlert) {
                TextField("List name", text: $newListName)
                Button("Create") {
                    Task { await createNewList() }
                }
                Button("Cancel", role: .cancel) {
                    newListName = ""
                }
            } message: {
                Text("Enter a name for your new list.")
            }
        }
    }

    // MARK: - Create New List

    private func createNewList() async {
        let name = newListName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        do {
            _ = try await libraryViewModel.repository.createCustomList(name: name)
            await libraryViewModel.refreshCustomLists()
            newListName = ""
        } catch {
            print("[LibraryView] Failed to create list: \(error)")
        }
    }

    // MARK: - Currently Reading Carousel

    private var currentlyReadingCarousel: some View {
        VStack(alignment: .leading, spacing: 12) {
            CollapsibleSectionHeader(
                title: "Reading",
                isCollapsed: $isReadingCollapsed
            )
            .padding(.horizontal, 16)

            if isReadingCollapsed {
                EmptyView()
            } else if libraryViewModel.currentlyReading.isEmpty {
                VStack(spacing: 10) {
                    //Image(systemName: "book.closed")
                    //    .font(.system(size: 32))
                    //    .foregroundStyle(.tertiary)

                    Text("No Books Yet")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)

                    Text("Search for a book and add it to\nCurrently Reading.")
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
                .background(Color(.backgroundSecondary))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.horizontal, 16)
            } else if libraryViewModel.currentlyReading.count == 1, let book = libraryViewModel.currentlyReading.first {
                NavigationLink {
                    BookDetailView(book: book.asOpenLibraryBook)
                } label: {
                    CurrentlyReadingCard(book: book)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)

            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(libraryViewModel.currentlyReading) { book in
                            NavigationLink {
                                BookDetailView(book: book.asOpenLibraryBook)
                            } label: {
                                CurrentlyReadingCard(book: book)
                                    .containerRelativeFrame(.horizontal) { width, _ in
                                        width * 0.8
                                    }
                            }
                            .scrollTransition { content, phase in
                                content
                                    .scaleEffect(phase.isIdentity ? 1.0 : 0.85)
                                    .opacity(phase.isIdentity ? 1.0 : 0.6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .scrollTargetLayout()
                }
                .scrollClipDisabled()

                .scrollTargetBehavior(.viewAligned)
            }
        }

        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    // MARK: - Shelves Section

    private var shelvesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            CollapsibleSectionHeader(
                title: "Shelves",
                isCollapsed: $isShelvesCollapsed
            )

            if !isShelvesCollapsed {
                ShelfPreviewCard(
                    status: .readlist,
                    books: libraryViewModel.readlistBooks
                )

                ShelfPreviewCard(
                    status: .read,
                    books: libraryViewModel.readBooks
                )

                ShelfPreviewCard(
                    status: .dnf,
                    books: libraryViewModel.dnfBooks
                )
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Custom Lists Section

    private var customListsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            CollapsibleSectionHeader(
                title: "Lists",
                isCollapsed: $isListsCollapsed,
                onAdd: { showingNewListAlert = true }
            )
            .padding(.horizontal, 16)

            if isListsCollapsed {
                EmptyView()
            } else {
                let columns = [
                GridItem(.flexible(), spacing: 12),
                GridItem(.flexible(), spacing: 12)
            ]

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(libraryViewModel.customLists) { list in
                    NavigationLink {
                        CustomListView(list: list)
                    } label: {
                        CustomListCard(
                            list: list,
                            coverSources: customListCovers[list.id] ?? []
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Custom List Cover Loading

    private func loadCustomListCovers() async {
        guard let repo = libraryViewModel.repository as? SupabaseListRepository else { return }

        for list in libraryViewModel.customLists {
            // Skip if already loaded
            if customListCovers[list.id] != nil { continue }

            do {
                let books = try await repo.fetchBooksInList(list.id)
                let sources: [CoverSource] = books.prefix(4).compactMap { book in
                    CoverSource.from(urlString: book.primaryCoverURL)
                }
                customListCovers[list.id] = sources
            } catch {
                customListCovers[list.id] = []
            }
        }
    }
}

// MARK: - Collapsible Section Header

private struct CollapsibleSectionHeader: View {
    let title: String
    @Binding var isCollapsed: Bool
    var onAdd: (() -> Void)? = nil

    var body: some View {
        HStack {
            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    isCollapsed.toggle()
                }
            } label: {
                HStack {
                    Text(title)
                        .font(.custom("AveriaSerifLibre-Bold", size: 20))
                        .foregroundStyle(.primary)

                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let onAdd {
                Button {
                    onAdd()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }

            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    isCollapsed.toggle()
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.primary)
                    .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                    .padding(.trailing, 6)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Currently Reading Card

private struct CurrentlyReadingCard: View {
    let book: SavedBook
    @Environment(\.colorScheme) private var colorScheme
    @State private var bgImage: UIImage?

    private let coverHeight: CGFloat = 100

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            BookCoverView(
                source: book.coverID.map { .id($0) },
                title: book.title,
                author: book.author,
                size: .medium,
                width: 73,
                maxHeight: coverHeight,
                onImageLoaded: { bgImage = $0 }
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(book.title)
                    .font(.custom("AveriaSerifLibre-Bold", size: 16))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                Text(book.author)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)

                Spacer(minLength: 0)

                // Progress bar
                if book.percentRead > 0 {
                    VStack(alignment: .leading, spacing: 3) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(.white.opacity(0.2))
                                    .frame(height: 4)

                                Capsule()
                                    .fill(.white.opacity(0.7))
                                    .frame(width: geo.size.width * book.percentRead, height: 4)
                            }
                        }
                        .frame(height: 4)

                        Text("\(Int(round(book.percentRead * 100)))%")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
            }
            .padding(.trailing, 12)
            .padding(.top, 4)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: coverHeight + 28)
        .background {
            if let bgImage {
                Image(uiImage: bgImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .blur(radius: 40, opaque: true)
                    //.overlay(colorScheme == .dark ? .white.opacity(0.20) : .black.opacity(0.20))
                    .opacity(0.9)


            } else {
                Color(.backgroundSecondary)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .glassEffect(.regular.tint(.backgroundPrimary).interactive(), in: .rect(cornerRadius: 18))
        //.shadow(color: Color.black.opacity(0.2), radius: 2)
    }
}

// MARK: - Shelf Preview Card

private struct ShelfPreviewCard: View {
    let status: ReadingStatus
    let books: [SavedBook]

    private let thumbWidth: CGFloat = 42
    private let thumbHeight: CGFloat = 63

    var body: some View {
        NavigationLink {
            BookListView(status: status)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                // Header row
                HStack {
                    Image(systemName: status.icon)
                        .font(.system(size: 15))
                        .foregroundStyle(.accent)

                    Text(status.label)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)

                    Spacer()

                    Text("\(books.count)")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }

                // Cover thumbnails
                if books.isEmpty {
                    HStack {
                        Text("No books yet")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(.tertiary)
                    }
                    .frame(height: thumbHeight)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(books.prefix(8)) { book in
                                BookCoverView(
                                    source: book.coverID.map { .id($0) },
                                    title: book.title,
                                    author: book.author,
                                    size: .medium,
                                    width: thumbWidth,
                                    maxHeight: thumbHeight,
                                    alignment: .bottomLeading
                                )
                            }
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .padding(14)
            .background(Color(.backgroundSecondary))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Custom List Card

private struct CustomListCard: View {
    let list: UserList
    let coverSources: [CoverSource]

    private let thumbSize: CGFloat = 44

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Overlapping cover stack
            ZStack(alignment: .bottomLeading) {
                if coverSources.isEmpty {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(.backgroundTertiary))
                        .frame(height: 70)
                        .overlay {
                            Image(systemName: "books.vertical")
                                .font(.system(size: 22))
                                .foregroundStyle(.quaternary)
                        }
                } else {
                    HStack(spacing: -10) {
                        ForEach(Array(coverSources.prefix(3).enumerated()), id: \.offset) { index, source in
                            BookCoverView(
                                source: source,
                                title: list.name,
                                author: "",
                                size: .medium,
                                width: thumbSize,
                                maxHeight: thumbSize * 1.5,
                                alignment: .bottomLeading
                            )
                            .zIndex(Double(3 - index))
                        }

                        Spacer()
                    }
                    .padding(.horizontal, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // List name and count
            VStack(alignment: .leading, spacing: 2) {
                Text(list.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if let count = list.bookCount, count > 0 {
                    Text("\(count) book\(count == 1 ? "" : "s")")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .background(Color(.backgroundSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

#Preview {
    LibraryView()
        .environment(LibraryViewModel())
}
