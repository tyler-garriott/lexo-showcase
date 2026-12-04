//
//  NowReadingBar.swift
//  lexo
//
//  Floating mini bar showing the active reading session.
//  Tapping opens ReadingSessionView as a full screen cover.
//

import SwiftUI

struct NowReadingBar: View {
    @Environment(ReadingSessionManager.self) var session
    @Environment(\.tabViewBottomAccessoryPlacement) var placement
    @State private var now = Date()

    @Binding var isExpanded: Bool

    var body: some View {
        Group {
            if placement == .inline {
                inlineLayout
            } else {
                expandedLayout
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            isExpanded = true
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                now = Date()
            }
        }
    }

    private var expandedLayout: some View {
        HStack(spacing: 12) {
            coverImage(size: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(session.book?.title ?? "")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .lineLimit(1)

                Text(session.book?.authorsDisplay ?? "")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Text(elapsedFormatted)
                .font(.system(size: 18, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(session.isPaused ? .secondary : .primary)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 16)
    }

    private var inlineLayout: some View {
        HStack(spacing: 8) {
            coverImage(size: 28)

            Text(session.book?.title ?? "")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .lineLimit(1)

            Spacer()

            Text(elapsedFormatted)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(session.isPaused ? .secondary : .primary)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 12)
    }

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

    // MARK: - Helpers

    @ViewBuilder
    private func coverImage(size: CGFloat) -> some View {
        let coverSource: CoverSource? = if let coverID = session.book?.coverI {
            .id(coverID)
        } else {
            session.coverImage.map { .image($0) }
        }
        BookCoverView(
            source: coverSource,
            title: session.book?.title ?? "",
            author: session.book?.authorsDisplay ?? "",
            size: .medium,
            width: size * (2.0 / 3.0),
            maxHeight: size,
            showOverlay: false,
            cornerRadius: 4,
            showShadow: false
        )
    }

}

#Preview {
    RootView()
        .environmentObject(AuthViewModel())
        .environment(LibraryViewModel())
        .environment(ReadingSessionManager())
}
