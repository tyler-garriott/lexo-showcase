//
//  ReadingSessionView.swift
//  lexo
//
//  "Now playing" style view for an active reading session.
//  Presented as a medium-height sheet with a translucent glass background.
//

import SwiftUI

struct ReadingSessionView: View {
    @Environment(ReadingSessionManager.self) var session
    @Environment(\.dismiss) private var dismiss
    @State private var now = Date()

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                coverView

                VStack(spacing: 4) {
                    Text(session.book?.title ?? "")
                        .font(.custom("AveriaSerifLibre-Bold", size: 20))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text(session.book?.authorsDisplay ?? "")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .padding(.horizontal, 32)

                Text(elapsedFormatted)
                    .font(.system(size: 48, weight: .light, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .opacity(session.isPaused ? 0.5 : 1.0)
                    .task {
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .seconds(1))
                            now = Date()
                        }
                    }

                // Controls: pause/play + finish
                HStack(spacing: 32) {
                    // Pause / Resume
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            session.togglePause()
                        }
                    } label: {
                        Image(systemName: session.isPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(.white)
                            .frame(width: 60, height: 60)
                            .background(.white.opacity(0.2))
                            .clipShape(Circle())
                    }

                    // Finish
                    Button {
                        session.requestStop()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(.white)
                            .frame(width: 60, height: 60)
                            .background(.white.opacity(0.2))
                            .clipShape(Circle())
                    }
                }

                Spacer()
            }
            .frame(maxWidth: .infinity)
            .background { backgroundView }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .tint(.white)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: Bindable(session).showPagePrompt) {
                LogProgressView(
                    bookTitle: session.book?.title ?? "",
                    bookAuthor: session.book?.authorsDisplay ?? "",
                    bookID: session.databaseBookID,
                    numberOfPages: session.book?.numberOfPagesMedian,
                    sessionID: session.sessionID,
                    sessionStartDate: session.startDate,
                    sessionDurationSeconds: session.accumulatedDuration,
                    onDismiss: {
                        Task { await session.confirmStop() }
                    },
                    onDiscard: {
                        Task { await session.discard() }
                    }
                )
            }
        }
    }

    // MARK: - Background

    @ViewBuilder
    private var backgroundView: some View {
        if let coverImage = session.coverImage {
            coverImage
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .blur(radius: 80, opaque: true)
                .overlay(Color.black.opacity(0.4))
                .ignoresSafeArea()
        } else if let color = session.averageColor {
            color
                .ignoresSafeArea()
                .overlay(Color.black.opacity(0.3))
        } else {
            Color.black.ignoresSafeArea()
        }
    }

    // MARK: - Cover

    /// Local computed property that reads `now` to create a SwiftUI
    /// dependency so the Text redraws every second.
    private var elapsedFormatted: String {
        var total = session.accumulatedDuration
        if let segStart = session.currentSegmentStart, !session.isPaused {
            total += now.timeIntervalSince(segStart)
        }
        let elapsed = Int(total)
        let hours = elapsed / 3600
        let minutes = (elapsed % 3600) / 60
        let seconds = elapsed % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private var coverSource: CoverSource? {
        // Prefer the cover ID so BookCoverView can load from cache
        // with correct aspect ratio measurement
        if let coverID = session.book?.coverI {
            return .id(coverID)
        }
        return session.coverImage.map { .image($0) }
    }

    private var coverView: some View {
        BookCoverView(
            source: coverSource,
            title: session.book?.title ?? "",
            author: session.book?.authorsDisplay ?? "",
            size: .large,
            width: 160,
            showOverlay: true,
            cornerRadius: 8,
            showShadow: false
        )
        .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
    }
}


