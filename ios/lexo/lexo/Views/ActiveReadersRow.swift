//
//  ActiveReadersRow.swift
//  lexo
//

import SwiftUI

struct ActiveReadersRow: View {
    let readers: [SupabaseReadingSessionService.ActiveReader]
    let currentUserID: UUID?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(sortedReaders) { reader in
                    ActiveReaderCard(
                        reader: reader,
                        isSelf: reader.userID == currentUserID
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    private var sortedReaders: [SupabaseReadingSessionService.ActiveReader] {
        readers.sorted { a, b in
            if a.userID == currentUserID { return true }
            if b.userID == currentUserID { return false }
            // Active readers come before recent ones
            if a.isActive != b.isActive { return a.isActive }
            return a.startedAt > b.startedAt
        }
    }
}

// MARK: - Card

private struct ActiveReaderCard: View {
    let reader: SupabaseReadingSessionService.ActiveReader
    let isSelf: Bool

    private let coverWidth: CGFloat = 72
    private let coverMaxHeight: CGFloat = 108
    private let avatarSize: CGFloat = 28
    
    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                BookCoverView(
                    source: CoverSource.from(urlString: reader.book.primaryCoverURL),
                    title: reader.book.title,
                    author: reader.book.author ?? "",
                    size: .medium,
                    width: coverWidth,
                    maxHeight: coverMaxHeight,
                    showOverlay: true,
                    cornerRadius: 3,
                    showShadow: true
                )
                .opacity(reader.isActive ? 1.0 : 0.5)

                avatarBadge
                    .offset(x: 6, y: 6)
            }

            Text(isSelf ? "You" : reader.displayName.components(separatedBy: " ").first ?? reader.displayName)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(reader.isActive ? .primary : .secondary)
                .lineLimit(1)
                .frame(width: coverWidth)
                .padding(.top, 2)

        }
    }

    // MARK: - Avatar Badge

    private var avatarBadge: some View {
        ZStack {
            avatarContent
                .frame(width: avatarSize, height: avatarSize)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(
                            reader.isActive
                                ? AnyShapeStyle(
                                    AngularGradient(
                                        gradient: Gradient(colors: [.green, .teal, .green]),
                                        center: .center
                                    )
                                )
                                : AnyShapeStyle(Color(.backgroundPrimary)),
                            lineWidth: reader.isActive ? 2 : 1.5
                        )
                )
        }
    }

    @ViewBuilder
    private var avatarContent: some View {
        if let urlString = reader.profile.avatarURL,
           let url = URL(string: urlString) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    initialsCircle
                }
            }
        } else {
            initialsCircle
        }
    }

    private var initialsCircle: some View {
        Circle()
            .fill(PostUserRow.avatarColor(for: reader.userID))
            .overlay(
                Text(reader.initial)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            )
    }
}
