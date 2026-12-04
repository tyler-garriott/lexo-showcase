//
//  ReviewSheet.swift
//  lexo
//
//  A sheet for rating and reviewing a book (1–5 stars + optional text).
//

import SwiftUI
import Auth

struct ReviewSheet: View {
    let book: OpenLibraryBook
    let bookDatabaseID: UUID
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedRating: Double = 0
    @State private var reviewText: String = ""
    @State private var existingPostID: UUID? = nil
    @State private var isLoading = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private let postService = SupabasePostService()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Book header
                bookHeader
                    .padding(.top, 24)
                    .padding(.bottom, 20)

                Divider()

                ScrollView {
                    VStack(spacing: 28) {
                        // Star rating
                        starPicker
                            .padding(.top, 28)

                        // Written review
                        reviewTextSection

                        Spacer(minLength: 24)
                    }
                    .padding(.horizontal, 24)
                }
            }
            .background(.backgroundSecondary)
            .navigationTitle(existingPostID == nil ? "Write a Review" : "Edit Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSubmitting ? "Saving…" : "Save") {
                        Task { await submit() }
                    }
                    .disabled(selectedRating == 0 || isSubmitting)
                    .fontWeight(.semibold)
                }
            }
            .overlay {
                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.background.opacity(0.5))
                }
            }
        }
        .task { await loadExistingReview() }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Book Header

    private var bookHeader: some View {
        HStack(spacing: 14) {
            BookCoverView(
                source: book.coverI.map { .id($0) },
                title: book.title,
                author: book.author,
                size: .medium,
                width: 52,
                maxHeight: 78,
                showOverlay: false,
                showShadow: false
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(book.title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .lineLimit(2)

                Text(book.authorsDisplay)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(.horizontal, 24)
    }

    // MARK: - Star Picker

    private var starPicker: some View {
        VStack(spacing: 10) {
            Text("Your Rating")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Stars fill the available width evenly so the drag position
            // maps cleanly to a rating value.
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(1...5, id: \.self) { star in
                        Image(systemName: starIcon(for: star))
                            .font(.system(size: 36))
                            .foregroundStyle(selectedRating >= Double(star) - 0.5 ? Color.yellow : Color.secondary.opacity(0.4))
                            .frame(maxWidth: .infinity)
                            .animation(.interactiveSpring(duration: 0.12), value: selectedRating)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { value in
                            let x = max(0.001, min(value.location.x, geo.size.width))
                            // Divide width into 10 equal buckets (0.5 per bucket)
                            let raw = (x / geo.size.width) * 10
                            let newRating = min(ceil(raw) * 0.5, 5.0)
                            guard newRating != selectedRating else { return }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            selectedRating = newRating
                        }
                )
            }
            .frame(height: 44)

            if selectedRating > 0 {
                HStack(spacing: 8) {
                    Text(ratingLabel)
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(.secondary)
                        .animation(.easeInOut(duration: 0.2), value: selectedRating)

                    Button {
                        withAnimation(.spring(duration: 0.2)) { selectedRating = 0 }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
    }

    private func starIcon(for position: Int) -> String {
        let pos = Double(position)
        if selectedRating >= pos {
            return "star.fill"
        } else if selectedRating >= pos - 0.5 {
            return "star.leadinghalf.filled"
        } else {
            return "star"
        }
    }

    private var ratingLabel: String {
        switch selectedRating {
        case 0.5: return "Hated it"
        case 1.0: return "Didn't like it"
        case 1.5: return "Didn't like it"
        case 2.0: return "It was ok"
        case 2.5: return "It was ok"
        case 3.0: return "Liked it"
        case 3.5: return "Liked it"
        case 4.0: return "Really liked it"
        case 4.5: return "Really liked it"
        case 5.0: return "It was amazing"
        default: return ""
        }
    }

    // MARK: - Review Text

    private var reviewTextSection: some View {
        VStack(spacing: 10) {
            Text("Review (optional)")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.background)

                if reviewText.isEmpty {
                    Text("Share your thoughts…")
                        .font(.system(size: 15, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .padding(12)
                }

                TextEditor(text: $reviewText)
                    .font(.system(size: 15, design: .rounded))
                    .frame(minHeight: 100)
                    .scrollContentBackground(.hidden)
                    .padding(8)
            }
            .frame(minHeight: 120)

            if let error = errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - Actions

    private func loadExistingReview() async {
        guard let userID = authViewModel.user?.id else { return }
        isLoading = true
        do {
            if let existing = try await postService.fetchUserReview(userID: userID, bookID: bookDatabaseID) {
                existingPostID = existing.id
                selectedRating = existing.rating ?? 0
                reviewText = existing.content ?? ""
            }
        } catch {
            // Non-critical — just start fresh
        }
        isLoading = false
    }

    private func submit() async {
        guard let userID = authViewModel.user?.id, selectedRating > 0 else { return }
        isSubmitting = true
        errorMessage = nil

        let content = reviewText.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            if let existingID = existingPostID {
                try await postService.updateReview(
                    postID: existingID,
                    rating: selectedRating,
                    content: content.isEmpty ? nil : content
                )
            } else {
                _ = try await postService.createPost(
                    userID: userID,
                    type: .review,
                    bookID: bookDatabaseID,
                    content: content.isEmpty ? nil : content,
                    rating: selectedRating
                )
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }

        isSubmitting = false
    }
}
