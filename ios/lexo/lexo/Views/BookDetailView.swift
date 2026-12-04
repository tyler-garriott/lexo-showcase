//
//  BookDetailView.swift
//  lexo
//
//  Created by Gavin Picard on 2/19/26.
//

import Foundation
import SwiftUI
import Auth

struct BookDetailView: View {
    let book: OpenLibraryBook
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(ReadingSessionManager.self) var session
    @Environment(LibraryViewModel.self) private var libraryViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var savedBook: SavedBook?
    @State private var coverImage: Image?
    @State private var coverUIImage: UIImage?
    @State private var averageColor: Color?
    @State private var sharedCoverFilename: String?
    @State private var sharedSmallCoverFilename: String?
    @State private var showingListsSheet = false
    @State private var showingReview = false
    @State private var showingLogProgress = false
    @State private var resolvedDatabaseBookID: UUID?
    @State private var latestReadingEvent: SupabaseReadingSessionService.LatestReadingEvent?
    @State private var hasLoadedReadingEvent = false
    @State private var readThroughs: [SupabaseReadingSessionService.ReadThrough] = []
    @State private var reviewRatings: [Double] = []
    @Namespace private var actionsNamespace
    private let supabaseBookService = SupabaseBookService()
    private let sessionService = SupabaseReadingSessionService.shared
    
    var body: some View {
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    heroSection
                        .background {
                            GeometryReader { heroGeo in
                                let heroMinY = heroGeo.frame(in: .global).minY
                                // When scrolling up (heroMinY > 0): move 1:1, pinned to top
                                // When scrolling down (heroMinY < 0): parallax at 0.4× speed
                                let offset = heroMinY > 0 ? -heroMinY : -heroMinY * 0.2
                                blurredBackground(width: geo.size.width*2)
                                    .frame(width: geo.size.width*2, height: geo.size.height*2)
                                    .clipped()
                                    .offset(y: offset)
                            }
                            .padding(.top, -500)
                            .padding(.horizontal, -0.5*geo.size.width*1)
                        }
                    detailPanel(screenHeight: geo.size.height)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background {
            Color.backgroundPrimary
                .ignoresSafeArea()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onAppear { lookUpSavedBook() }
        .task { await loadLatestReadingEvent() }
        .task { await loadReviewRatings() }
        .onChange(of: libraryViewModel.shelfBooks) { _, _ in
            lookUpSavedBook()
        }
        .onChange(of: showingReview) { _, showing in
            if !showing {
                Task { await loadReviewRatings() }
            }
        }
        .onChange(of: showingLogProgress) { _, showing in
            if !showing {
                Task { await refreshAfterProgressChange() }
            }
        }
        .onChange(of: session.isActive) { wasActive, isActive in
            if wasActive && !isActive {
                Task { await refreshAfterProgressChange() }
            }
        }
        .sheet(isPresented: $showingListsSheet) {
            ManageListsSheet(
                book: book,
                savedBook: $savedBook
            )
        }
        .sheet(isPresented: $showingReview) {
            if let dbID = resolvedDatabaseBookID {
                ReviewSheet(book: book, bookDatabaseID: dbID)
            }
        }
        .navigationDestination(isPresented: $showingLogProgress) {
            LogProgressView(
                bookTitle: book.title,
                bookAuthor: book.authorsDisplay,
                bookID: resolvedDatabaseBookID,
                numberOfPages: book.numberOfPagesMedian,
                sessionID: nil,
                sessionStartDate: nil,
                sessionDurationSeconds: nil,
                onDismiss: { showingLogProgress = false }
            )
        }
    }

    // MARK: - Blurred Background

    @ViewBuilder
    private func blurredBackground(width: CGFloat) -> some View {
        ZStack {
            Color(.backgroundPrimary)
            if let coverImage {
                coverImage
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: width)
                    .blur(radius: 50, opaque: true)
                    .overlay(colorScheme == .dark ? Color.black.opacity(0.25) : Color.white.opacity(0.05))
                    .clipped()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black.opacity(0.9), location: 0.2),
                                .init(color: .black.opacity(0.4), location: 0.3),
                                .init(color: .clear, location: 0.5),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
        }
    }

    // MARK: - Hero Section

    private var heroSection: some View {
        VStack(spacing: 12) {
            BookCoverView(
                source: book.coverI.map { .id($0) },
                title: book.title,
                author: book.author,
                size: .large,
                width: 180,
                maxHeight: 260,
                onImageLoaded: { uiImage in
                    coverUIImage = uiImage
                    coverImage = Image(uiImage: uiImage)
                    if let uiColor = uiImage.averageColor {
                        averageColor = Color(uiColor)
                    }
                    Task {
                        await cacheCoverImageToSharedContainer(uiImage)
                        await cacheSmallCoverToSharedContainer()
                    }
                }
            )

            VStack(spacing: 6) {
                Text(book.title)
                    .font(.custom("AveriaSerifLibre-Bold", size: 22))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)

                Text(book.authorsDisplay)
                    .font(.system(size: 15, design: .rounded))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 12)

            heroActions
        }
        .padding(.top, 12)
        .padding(.bottom, 16)
    }

    // MARK: - Hero Actions

    private let postService = SupabasePostService()

    private var isSessionForThisBook: Bool {
        session.isActive && session.book?.id == book.id
    }

    private enum ReadingState {
        case noEvents
        case inProgress
        case finished
    }

    private var readingState: ReadingState {
        guard hasLoadedReadingEvent, let event = latestReadingEvent else { return .noEvents }
        return event.isFinished ? .finished : .inProgress
    }

    @ViewBuilder
    private var heroActions: some View {
        if savedBook == nil {
            GlassEffectContainer(spacing: 24) {
                addToLibraryPill
            }
            .frame(width: actionRowWidth)
        } else if !hasLoadedReadingEvent {
            GlassEffectContainer(spacing: 48) {
                HStack(spacing: 32) {
                    shelfCircleMenu
                    reviewCircleButton
                }
            }
            .transition(.opacity)
        } else {
            HStack(spacing: 48) {
                HStack(spacing: 32) {
                    switch readingState {
                    case .noEvents:
                        startReadingCircleButton
                            .glassEffectID("action-primary", in: actionsNamespace)
                            .transition(.blurReplace)
                    case .inProgress:
                        logCircleButton
                            .glassEffectID("action-primary", in: actionsNamespace)
                            .transition(.blurReplace)
                        sessionCircleButton
                            .glassEffectID("action-secondary", in: actionsNamespace)
                            .transition(.blurReplace)
                    case .finished:
                        reReadCircleButton
                            .glassEffectID("action-primary", in: actionsNamespace)
                            .transition(.blurReplace)
                    }

                    shelfCircleMenu
                    reviewCircleButton
                }
            }
        }
    }

    // MARK: - Circle Buttons

    private let circleSize: CGFloat = 56
    private let circleSpacing: CGFloat = 16
    private var actionRowWidth: CGFloat { circleSize * 4 + circleSpacing * 3 }

    private var isShelfOutOfSync: Bool {
        guard hasLoadedReadingEvent else { return false }
        guard let status = savedBook?.status else { return false }
        if status == .dnf { return false }
        switch readingState {
        case .noEvents:
            return status != .readlist
        case .inProgress:
            return status != .reading
        case .finished:
            return status != .read
        }
    }

    private var shelfCircleMenu: some View {
        Menu {
            shelfMenuContent
        } label: {
            circleLabel(
                icon: savedBook?.status.icon ?? "book.fill",
                title: savedBook?.status == .reading ? "Reading" : (savedBook?.status.label ?? "Shelf"),
                tinted: false,
                badge: isShelfOutOfSync
            )
        }
        .tint(.primary)
    }

    private var startReadingCircleButton: some View {
        Button {
            Task { await startReading() }
        } label: {
            circleLabel(icon: "play.fill", title: "Start")
        }
        .buttonStyle(.plain)
    }

    private var isSessionActiveForAnotherBook: Bool {
        session.isActive && !isSessionForThisBook
    }

    private var sessionCircleButton: some View {
        Group {
            if isSessionForThisBook {
                Button {
                    session.showFullScreen = true
                } label: {
                    circleLabel(icon: "waveform", title: "Active")
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    Task { await startOrStopSession() }
                } label: {
                    circleLabel(icon: "play.fill", title: "Read Mode")
                        .opacity(session.isActive ? 0.4 : 1.0)
                }
                .buttonStyle(.plain)
                .disabled(session.isActive)
            }
        }
    }

    private var logCircleButton: some View {
        Button {
            Task { await openLogProgress() }
        } label: {
            circleLabel(icon: "square.and.pencil", title: "Log")
        }
        .buttonStyle(.plain)
    }

    private var reReadCircleButton: some View {
        Button {
            Task { await startReading() }
        } label: {
            circleLabel(icon: "arrow.counterclockwise", title: "Re-read")
        }
        .buttonStyle(.plain)
    }

    private var reviewCircleButton: some View {
        Button {
            showingReview = true
        } label: {
            circleLabel(icon: "star", title: "Review")
        }
        .buttonStyle(.plain)
        .disabled(resolvedDatabaseBookID == nil)
    }

    private func circleLabel(icon: String, title: String, tinted: Bool = false, badge: Bool = false) -> some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .backgroundStyle(.primary)
                    .frame(width: circleSize, height: circleSize)
                    .glassEffect(.regular.interactive())
                    .clipShape(Circle())

                if badge {
                    Circle()
                        .fill(Color(.decorativeMustard))
                        .frame(width: 10, height: 10)
                        .overlay(
                            Circle().stroke(Color.primary.opacity(0.3), lineWidth: 1)
                        )
                        .offset(x: 1, y: 1)
                }
            }
            Text(title)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)
        }
    }

    // MARK: - Add to Library Pill

    private var addToLibraryPill: some View {
        Menu {
            ForEach(ReadingStatus.shelves, id: \.self) { status in
                Button {
                    Task { await setShelf(status) }
                } label: {
                    Label(
                        status == .reading ? "Reading" : status.label,
                        systemImage: status.icon
                    )
                }
            }
        } label: {
            Label {
                Text("Add to Library")
            } icon: {
                Image(systemName: "plus")
            }
            .font(.system(size: 20, weight: .semibold, design: .rounded))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)
        }
        .buttonStyle(.glassProminent)
        .tint(.accent)
    }

    // MARK: - Shared Menu Content

    private var expectedShelf: ReadingStatus? {
        switch readingState {
        case .noEvents: return .readlist
        case .inProgress: return .reading
        case .finished: return .read
        }
    }

    @ViewBuilder
    private var shelfMenuContent: some View {
        if isShelfOutOfSync, let expected = expectedShelf {
            Button {
                Task { await setShelf(expected) }
            } label: {
                Label(
                    "Move to \"\(expected == .reading ? "Reading" : expected.label)\"",
                    systemImage: "arrow.right.circle"
                )
            }

            Divider()
        }

        ForEach(ReadingStatus.shelves, id: \.self) { status in
            Button {
                Task { await setShelf(status) }
            } label: {
                Label(
                    status == .reading ? "Reading" : status.label,
                    systemImage: savedBook?.status == status ? "checkmark" : status.icon
                )
            }
        }

        Divider()

        Button {
            showingListsSheet = true
        } label: {
            Label("Add to List", systemImage: "list.bullet")
        }

        if savedBook != nil {
            Divider()
            Button(role: .destructive) {
                Task { await removeFromLibrary() }
            } label: {
                Label("Remove from Library", systemImage: "trash")
            }
        }
    }

    // MARK: - Actions

    private func setShelf(_ status: ReadingStatus) async {
        do {
            try await libraryViewModel.setShelf(book, status: status)
            withAnimation(.easeInOut(duration: 0.3)) {
                savedBook = libraryViewModel.savedBook(for: book.key)
            }
        } catch {
            print("[BookDetailView] Failed to set shelf: \(error)")
        }
    }

    private func removeFromLibrary() async {
        do {
            try await libraryViewModel.removeFromShelf(bookKey: book.key)
            withAnimation(.easeInOut(duration: 0.3)) {
                savedBook = nil
                latestReadingEvent = nil
                readThroughs = []
                hasLoadedReadingEvent = false
            }
        } catch {
            print("[BookDetailView] Failed to remove from library: \(error)")
        }
    }

    /// "Start Reading" / "Re-read": moves to reading shelf, posts, and creates a 0-progress event.
    private func startReading() async {
        guard let userID = authViewModel.user?.id else { return }

        let maxPages = Double(book.numberOfPagesMedian ?? 0)

        // Optimistic update: immediately reflect the new state
        withAnimation(.bouncy(duration: 0.4)) {
            latestReadingEvent = .init(id: UUID(), progressValue: 0, progressMax: maxPages)
            savedBook?.status = .reading
        }

        do {
            try await libraryViewModel.setShelf(book, status: .reading)
            savedBook = libraryViewModel.savedBook(for: book.key)

            let databaseBook = try await supabaseBookService.materializeBookIfNeeded(from: book)

            _ = try await postService.createPost(
                userID: userID,
                type: .startedReading,
                bookID: databaseBook.id,
                content: nil
            )

            _ = try await sessionService.insertReadingEvent(
                userID: userID,
                bookID: databaseBook.id,
                progressUnit: "page",
                progressValue: 0,
                progressMax: maxPages,
                source: "manual"
            )

            await loadLatestReadingEvent()
        } catch {
            print("[BookDetailView] Start reading failed: \(error)")
        }
    }

    private func startOrStopSession() async {
        if isSessionForThisBook {
            session.requestStop()
        } else {
            do {
                try await libraryViewModel.setShelf(book, status: .reading)
                savedBook = libraryViewModel.savedBook(for: book.key)

                if sharedCoverFilename == nil, let coverUIImage {
                    await cacheCoverImageToSharedContainer(coverUIImage)
                }
                if sharedSmallCoverFilename == nil {
                    await cacheSmallCoverToSharedContainer()
                }
                let databaseBook = try await supabaseBookService.materializeBookIfNeeded(from: book)
                await session.start(
                    book: book,
                    databaseBookID: databaseBook.id,
                    coverImage: coverImage,
                    averageColor: averageColor,
                    sharedCoverFilename: sharedCoverFilename,
                    sharedSmallCoverFilename: sharedSmallCoverFilename
                )
            } catch {
                print("[ReadingSession] Failed to resolve database book: \(error)")
            }
        }
    }

    private func loadLatestReadingEvent() async {
        guard let userID = authViewModel.user?.id else { return }
        do {
            let databaseBook = try await supabaseBookService.materializeBookIfNeeded(from: book)
            resolvedDatabaseBookID = databaseBook.id
            async let eventFetch = sessionService.fetchLatestReadingEvent(
                userID: userID, bookID: databaseBook.id
            )
            async let throughsFetch = sessionService.fetchReadThroughs(
                userID: userID, bookID: databaseBook.id
            )
            let event = try await eventFetch
            let throughs = try await throughsFetch
            withAnimation(.easeInOut(duration: 0.3)) {
                latestReadingEvent = event
                readThroughs = throughs
                hasLoadedReadingEvent = true
            }
        } catch {
            print("[BookDetailView] Failed to load reading event: \(error)")
            withAnimation(.easeInOut(duration: 0.3)) {
                hasLoadedReadingEvent = true
            }
        }
    }

    private func loadReviewRatings() async {
        do {
            let databaseBook = try await supabaseBookService.materializeBookIfNeeded(from: book)
            let ratings = try await postService.fetchBookReviewRatings(bookID: databaseBook.id)
            withAnimation(.easeInOut(duration: 0.3)) {
                reviewRatings = ratings
            }
        } catch {
            print("[BookDetailView] Failed to load review ratings: \(error)")
        }
    }

    private func handleReadThroughDeleted() async {
        await loadLatestReadingEvent()
        if let expected = expectedShelf, savedBook?.status != .dnf, savedBook?.status != expected {
            await setShelf(expected)
        }
    }

    private func refreshAfterProgressChange() async {
        await loadLatestReadingEvent()
        if let userID = authViewModel.user?.id {
            await libraryViewModel.loadShelf(userID: userID)
            withAnimation(.easeInOut(duration: 0.3)) {
                lookUpSavedBook()
            }
        }
    }

    // MARK: - Detail Panel

    private func detailPanel(screenHeight: CGFloat) -> some View {
        VStack(spacing: 20) {
            readingJourneySection

            // MARK: Metadata bar
            if book.firstPublishYear != nil || book.numberOfPagesMedian != nil || book.ratingsAverage != nil {
                HStack(spacing: 0) {
                    if let year = book.firstPublishYear {
                        metadataItem(icon: "calendar", label: "Year", value: String(year))
                        if book.numberOfPagesMedian != nil || book.ratingsAverage != nil {
                            Divider().frame(height: 36)
                        }
                    }
                    if let pages = book.numberOfPagesMedian {
                        metadataItem(icon: "book.pages", label: "Pages", value: String(pages))
                        if book.ratingsAverage != nil {
                            Divider().frame(height: 36)
                        }
                    }
                    if let rating = book.ratingsAverage {
                        metadataItem(icon: "star.fill", label: "Rating", value: String(format: "%.1f", rating))
                    }
                }
                .padding(.vertical, 14)
                .background(.backgroundSecondary)
                .cornerRadius(12)
            }

            // MARK: Review Distribution
            if !reviewRatings.isEmpty {
                reviewDistributionGraph
            }

            // MARK: Publisher
           /* if let publishers = book.publisher, let first = publishers.first {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Publisher")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    Text(first)
                        .font(.system(size: 15, design: .rounded))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }*/
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity, minHeight: screenHeight, alignment: .top)
        .background(Color(.backgroundPrimary))
        .clipShape(
            UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24)
        )
    }

    private func lookUpSavedBook() {
        savedBook = libraryViewModel.savedBook(for: book.key)
    }

    @MainActor
    private func openLogProgress() async {
        do {
            let databaseBook = try await supabaseBookService.materializeBookIfNeeded(from: book)
            resolvedDatabaseBookID = databaseBook.id
            showingLogProgress = true
        } catch {
            print("[BookDetailView] Failed to resolve database book: \(error)")
        }
    }

    // MARK: - Metadata Item

    private func metadataItem(icon: String, label: String, value: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
            Text(label)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
    
    // MARK: - Review Distribution Graph

    private var reviewDistributionGraph: some View {
        let buckets: [Double] = stride(from: 0.5, through: 5.0, by: 0.5).map { $0 }
        let counts = buckets.map { bucket in
            reviewRatings.filter { $0 == bucket }.count
        }
        let maxCount = counts.max() ?? 1
        let average = reviewRatings.reduce(0, +) / Double(reviewRatings.count)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 4) {
                    Text("Community Ratings")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)

                    Text("(\(reviewRatings.count))")
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                HStack(spacing: 3) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.yellow)
                    Text(String(format: "%.1f", average))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                }
            }

            VStack(spacing: 0) {
                // Bars
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(buckets.enumerated()), id: \.offset) { index, _ in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Color.accent)
                            .frame(
                                height: maxCount > 0
                                    ? max(4, CGFloat(counts[index]) / CGFloat(maxCount) * 80)
                                    : 4
                            )
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 84)

                // Labels row — fixed height, only whole stars labeled
                HStack(spacing: 4) {
                    ForEach(Array(buckets.enumerated()), id: \.offset) { _, bucket in
                        Text(bucket.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(bucket))" : "")
                            .font(.system(size: 9, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 14)
            }
        }
        .padding(16)
        .background(Color(.backgroundSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Reading Journey

    @ViewBuilder
    private var readingJourneySection: some View {
        if savedBook != nil, hasLoadedReadingEvent {
            VStack(alignment: .leading, spacing: 12) {
               // Text("Reading Journey")
                //    .font(.system(size: 18, weight: .bold, design: .rounded))

                if readThroughs.isEmpty {
                    emptyJourneyCard
                } else if readThroughs.count == 1 {
                    NavigationLink {
                        ReadThroughDetailView(
                            readThrough: readThroughs[0],
                            bookTitle: book.title,
                            onDelete: { await handleReadThroughDeleted() }
                        )
                    } label: {
                        ReadThroughCard(readThrough: readThroughs[0])
                    }
                    .buttonStyle(.plain)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(readThroughs.reversed()) { readThrough in
                                NavigationLink {
                                    ReadThroughDetailView(
                                        readThrough: readThrough,
                                        bookTitle: book.title,
                                        onDelete: { await handleReadThroughDeleted() }
                                    )
                                } label: {
                                    ReadThroughCard(readThrough: readThrough)
                                    .containerRelativeFrame(.horizontal) { width, _ in
                                        width - 56
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollClipDisabled()
            }

                if isShelfOutOfSync, let expected = expectedShelf {
                    shelfSyncHint(expected: expected)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func shelfSyncHint(expected: ReadingStatus) -> some View {
        let expectedLabel = expected == .reading ? "Reading" : expected.label
        let currentLabel = savedBook?.status == .reading ? "Reading" : (savedBook?.status.label ?? "")

        return Button {
            Task { await setShelf(expected) }
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(.decorativeMustard))
                    .frame(width: 8, height: 8)

                Text("On \"\(currentLabel)\" shelf — move to \"\(expectedLabel)\"?")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.secondary)

                Spacer()

                Text("Move")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(.decorativeMustard))
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(Color(.decorativeMustard).opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var emptyJourneyCard: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .stroke(Color(.borderSubtle), lineWidth: 3.5)
                Image(systemName: "book.closed")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 4) {
                Text("No reading history")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Text("Start reading to track your journey")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color(.backgroundSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// Fetches the small OpenLibrary cover and writes it to the shared container
    /// for the compact Dynamic Island.
    private func cacheSmallCoverToSharedContainer() async {
        guard let coverID = book.coverI,
              let url = CoverURLHelper.url(for: coverID, size: .small),
              let smallImage = await ImageCache.shared.image(for: url) else { return }

        do {
            guard let data = smallImage.jpegData(compressionQuality: 0.85) else { return }
            guard let containerURL = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: AppConstants.appGroupID
            ) else { return }

            let coversDir = containerURL.appendingPathComponent("covers", isDirectory: true)
            try FileManager.default.createDirectory(at: coversDir, withIntermediateDirectories: true)

            let safeID = book.id
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: ":", with: "_")
                .replacingOccurrences(of: " ", with: "_")

            let filename = "cover_small_\(safeID).jpg"
            let fileURL = coversDir.appendingPathComponent(filename)
            try data.write(to: fileURL, options: [.atomic])

            await MainActor.run {
                self.sharedSmallCoverFilename = "covers/\(filename)"
            }
        } catch {
            print("[CoverCache] Small cover error:", error)
        }
    }

    private func cacheCoverImageToSharedContainer(_ uiImage: UIImage) async {
        do {
            guard let data = uiImage.jpegData(compressionQuality: 0.85) else {
                print("[CoverCache] Failed to create JPEG data")
                return
            }

            guard let containerURL = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: AppConstants.appGroupID
            ) else {
                print("[CoverCache] Failed to get App Group container for \(AppConstants.appGroupID)")
                return
            }

            let coversDir = containerURL.appendingPathComponent("covers", isDirectory: true)
            try FileManager.default.createDirectory(at: coversDir, withIntermediateDirectories: true)

            let safeID = book.id
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: ":", with: "_")
                .replacingOccurrences(of: " ", with: "_")

            let filename = "cover_\(safeID).jpg"
            let fileURL = coversDir.appendingPathComponent(filename)

            try data.write(to: fileURL, options: [.atomic])

            print("[CoverCache] Wrote cover to:", fileURL.path)
            print("[CoverCache] File exists after write:", FileManager.default.fileExists(atPath: fileURL.path))

            await MainActor.run {
                self.sharedCoverFilename = "covers/\(filename)"
                print("[CoverCache] sharedCoverFilename set to:", self.sharedCoverFilename ?? "nil")
            }
        } catch {
            print("[CoverCache] Error:", error)
        }
    }
}

// MARK: - ReadThroughDetailView

private struct ReadThroughDetailView: View {
    let readThrough: SupabaseReadingSessionService.ReadThrough
    let bookTitle: String
    var onDelete: (() async -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteAlert = false
    @State private var isDeleting = false

    private let sessionService = SupabaseReadingSessionService.shared

    private var events: [SupabaseReadingSessionService.ReadingEventRow] {
        readThrough.events
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                headerSection
                statsRow
                Divider()
                timelineSection
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
        }
        .background(Color(.backgroundPrimary))
        .navigationTitle("Read #\(readThrough.id)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .destructiveAction) {
                Button(role: .destructive) {
                    showDeleteAlert = true
                } label: {
                    if isDeleting {
                        ProgressView()
                    } else {
                        Image(systemName: "trash")
                            .foregroundStyle(.red)
                    }
                }
                .disabled(isDeleting)
            }
        }
        .alert(
            "Delete Read #\(readThrough.id)?",
            isPresented: $showDeleteAlert
        ) {
            Button("Delete", role: .destructive) {
                Task { await performDelete() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently remove \(events.count) progress update\(events.count == 1 ? "" : "s") and any posts linked to this read-through. This cannot be undone.")
        }
    }

    private func performDelete() async {
        isDeleting = true
        do {
            let eventIDs = events.map(\.id)
            try await sessionService.deleteReadThrough(eventIDs: eventIDs)
            await onDelete?()
            dismiss()
        } catch {
            print("[ReadThroughDetailView] Delete failed: \(error)")
            isDeleting = false
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(spacing: 14) {
            ReadThroughProgressRing(
                fraction: readThrough.fraction,
                isFinished: readThrough.isFinished
            )
            .frame(width: 96, height: 96)

            Text(bookTitle)
                .font(.custom("AveriaSerifLibre-Bold", size: 20))
                .multilineTextAlignment(.center)

            Text(dateRangeText)
                .font(.system(size: 14, design: .rounded))
                .foregroundStyle(.secondary)

            if readThrough.isFinished {
                Label("Completed", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(.decorativeTeal))
            } else {
                Text("\(Int(round(readThrough.fraction * 100)))% complete")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(.accent))
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Stats

    private var statsRow: some View {
        HStack(spacing: 0) {
            statItem(label: "Events", value: "\(events.count)")
            Divider().frame(height: 36)
            statItem(label: "Duration", value: durationText)
            if let unit = events.last?.progressUnit, unit == "page", let max = events.last?.progressMax, max > 0 {
                Divider().frame(height: 36)
                statItem(label: "Pages", value: "\(Int(max))")
            }
        }
        .padding(.vertical, 12)
        .background(Color(.backgroundSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func statItem(label: String, value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
            Text(label)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var durationText: String {
        let days = Calendar.current.dateComponents([.day], from: readThrough.startDate, to: readThrough.latestDate).day ?? 0
        if days == 0 { return "Today" }
        if days == 1 { return "1 day" }
        return "\(days) days"
    }

    // MARK: - Timeline

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Progress Timeline")
                .font(.custom("AveriaSerifLibre-Bold", size: 16))
                .padding(.bottom, 16)

            ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                timelineRow(event: event, index: index, isLast: index == events.count - 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func timelineRow(event: SupabaseReadingSessionService.ReadingEventRow, index: Int, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            // Timeline bar
            VStack(spacing: 0) {
                Circle()
                    .fill(dotColor(for: event, isLast: isLast))
                    .frame(width: 12, height: 12)

                if !isLast {
                    Rectangle()
                        .fill(Color(.borderSubtle))
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 12)

            // Content
            VStack(alignment: .leading, spacing: 4) {
                Text(eventLabel(for: event, index: index, isLast: isLast))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))

                if event.progressValue > 0 || index > 0 {
                    Text(progressDescription(for: event))
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                if isLast && readThrough.isFinished {
                    Label("Finished", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(.decorativeTeal))
                        .padding(.top, 2)
                }
            }
            .padding(.bottom, isLast ? 0 : 20)

            Spacer(minLength: 0)

            // Date
            Text(shortDate(event.date))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(.tertiary)
                .padding(.top, 1)
        }
    }

    // MARK: - Helpers

    private func dotColor(for event: SupabaseReadingSessionService.ReadingEventRow, isLast: Bool) -> Color {
        if isLast && readThrough.isFinished {
            return Color(.decorativeTeal)
        }
        if event.progressValue == 0 {
            return Color(.accent)
        }
        return Color(.accent).opacity(0.6)
    }

    private func eventLabel(for event: SupabaseReadingSessionService.ReadingEventRow, index: Int, isLast: Bool) -> String {
        if index == 0 && event.progressValue == 0 {
            return "Started reading"
        }
        if isLast && readThrough.isFinished {
            return "Finished reading"
        }
        return "Progress update"
    }

    private func progressDescription(for event: SupabaseReadingSessionService.ReadingEventRow) -> String {
        let pct = Int(round(event.fraction * 100))
        if event.progressUnit == "page" {
            let val = Int(event.progressValue)
            let max = Int(event.progressMax)
            return max > 0 ? "Page \(val) of \(max) (\(pct)%)" : "\(pct)%"
        }
        return "\(pct)%"
    }

    private var dateRangeText: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM d, yyyy"
        let start = fmt.string(from: readThrough.startDate)
        if readThrough.isFinished {
            return "\(start) – \(fmt.string(from: readThrough.latestDate))"
        }
        return "Started \(start)"
    }

    private func shortDate(_ date: Date) -> String {
        let fmt = DateFormatter()
        let cal = Calendar.current
        if cal.isDateInToday(date) {
            fmt.dateFormat = "h:mm a"
        } else if cal.component(.year, from: date) == cal.component(.year, from: Date()) {
            fmt.dateFormat = "MMM d"
        } else {
            fmt.dateFormat = "MMM d, yyyy"
        }
        return fmt.string(from: date)
    }
}

// MARK: - ReadThroughCard

private struct ReadThroughCard: View {
    let readThrough: SupabaseReadingSessionService.ReadThrough

    var body: some View {
        HStack(spacing: 16) {
            ReadThroughProgressRing(
                fraction: readThrough.fraction,
                isFinished: readThrough.isFinished
            )
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 4) {
                Text("Read #\(readThrough.id)")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))

                Text(dateRangeText)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.secondary)

                if readThrough.isFinished {
                    Label("Completed", systemImage: "checkmark")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(.decorativeTeal))
                } else {
                    Text("\(Int(round(readThrough.fraction * 100)))% complete")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(.accent))
                }
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color(.backgroundSecondary))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var dateRangeText: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM d, yyyy"
        let start = fmt.string(from: readThrough.startDate)
        if readThrough.isFinished {
            return "\(start) – \(fmt.string(from: readThrough.latestDate))"
        }
        return "Started \(start)"
    }
}

// MARK: - ReadThroughProgressRing

private struct ReadThroughProgressRing: View {
    let fraction: Double
    let isFinished: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color(.borderSubtle), lineWidth: 3.5)

            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    isFinished ? Color(.decorativeTeal) : Color(.accent),
                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.4), value: fraction)

            if isFinished {
                Image(systemName: "checkmark")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color(.decorativeTeal))
            } else {
                Text("\(Int(round(fraction * 100)))%")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
            }
        }
    }
}

// MARK: - Preview

private let sampleBookJSON = """
{
    "key": "/works/OL45804W",
    "title": "Fantastic Mr Fox",
    "author_name": ["Roald Dahl"],
    "first_publish_year": 1970,
    "cover_i": 6498519,
    "isbn": ["0140328726"],
    "publisher": ["Puffin Books"],
    "number_of_pages_median": 96,
    "ratings_average": 4.21
}
"""

#Preview {
    RootView()
        .environmentObject(AuthViewModel())
        .environment(LibraryViewModel())
        .environment(ReadingSessionManager())
}
