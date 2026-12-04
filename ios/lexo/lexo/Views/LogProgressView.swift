//
//  LogProgressView.swift
//  lexo
//
//  Replaces PagePromptView. Presented as a sheet when a reading session ends.
//  Lets the user log progress (pages or percent), write an optional post,
//  and optionally share as a progress_update post.
//

import SwiftUI
import Supabase

struct LogProgressView: View {
    let bookTitle: String
    let bookAuthor: String
    let bookID: UUID?
    let numberOfPages: Int?
    let sessionID: UUID?
    let sessionStartDate: Date?
    /// Actual reading duration in seconds (excludes paused time). Nil when no active session.
    var sessionDurationSeconds: TimeInterval?
    var onDismiss: () -> Void
    var onDiscard: (() -> Void)?

    @EnvironmentObject var authViewModel: AuthViewModel

    @State private var progressUnit: ProgressUnit = .pages
    @State private var pageText = ""
    @State private var totalPagesText = ""
    @State private var percentText = ""
    @State private var postContent = ""
    @State private var shareAsPost = true
    @State private var isSaving = false
    @State private var didLoadPreference = false

    private let sessionService = SupabaseReadingSessionService.shared
    private let postService = SupabasePostService()
    private let userBookService = SupabaseUserBookService()

    enum ProgressUnit: String, CaseIterable {
        case pages = "Pages"
        case percent = "Percent"
    }

    private var sessionDuration: String {
        guard let seconds = sessionDurationSeconds, seconds > 0 else { return "0:00" }
        let elapsed = Int(seconds)
        let hours = elapsed / 3600
        let minutes = (elapsed % 3600) / 60
        let secs = elapsed % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    @FocusState private var focusedField: FocusField?

    private enum FocusField {
        case page, totalPages, percent, note
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {

                // MARK: Duration badge (only from active session)
                if sessionDurationSeconds != nil {
                    HStack(spacing: 6) {
                        Image(systemName: "clock")
                            .font(.system(size: 13, weight: .medium))
                        Text(sessionDuration)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
                }

                // MARK: Progress input card
                VStack(spacing: 16) {
                    Text("Progress")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    // Unit toggle + input
                    HStack(spacing: 12) {
                        unitIconButton(unit: .pages, icon: "book")
                        unitIconButton(unit: .percent, icon: "percent")

                        Divider()
                            .frame(height: 24)

                        switch progressUnit {
                        case .pages:
                            TextField("Page", text: $pageText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .font(.system(size: 20, weight: .medium, design: .rounded))
                                .focused($focusedField, equals: .page)

                            Text("of")
                                .foregroundStyle(.tertiary)
                                .font(.system(size: 16, design: .rounded))

                            TextField(numberOfPages.map { "\($0)" } ?? "Total", text: $totalPagesText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .font(.system(size: 20, weight: .medium, design: .rounded))
                                .frame(width: 64)
                                .focused($focusedField, equals: .totalPages)

                        case .percent:
                            Spacer()

                            TextField("0", text: $percentText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .font(.system(size: 20, weight: .medium, design: .rounded))
                                .focused($focusedField, equals: .percent)

                            Text("%")
                                .foregroundStyle(.tertiary)
                                .font(.system(size: 16, design: .rounded))
                        }
                    }

                    // Progress bar
                    if isInputValid {
                        GeometryReader { geo in
                            Capsule()
                                .fill(Color(.backgroundTertiary))
                                .frame(height: 6)
                                .overlay(alignment: .leading) {
                                    Capsule()
                                        .fill(Color(.accent))
                                        .frame(width: max(geo.size.width * fraction, 6), height: 6)
                                }
                        }
                        .frame(height: 6)
                        .animation(.easeInOut(duration: 0.3), value: fraction)
                    }
                }
                .padding(16)
                .background(Color(.backgroundSecondary))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                // MARK: Note card
                VStack(spacing: 12) {
                    Text("Note")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    TextField("What are you thinking about?", text: $postContent, axis: .vertical)
                        .lineLimit(3...8)
                        .font(.system(size: 16, design: .rounded))
                        .focused($focusedField, equals: .note)
                }
                .padding(16)
                .background(Color(.backgroundSecondary))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                // MARK: Share toggle
                HStack {
                    Label("Share as post", systemImage: "square.and.arrow.up")
                        .font(.system(size: 15, design: .rounded))
                    Spacer()
                    Toggle("", isOn: $shareAsPost)
                        .labelsHidden()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color(.backgroundSecondary))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                // MARK: Save button
                Button {
                    Task { await save() }
                } label: {
                    Group {
                        if isSaving {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Text("Save")
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .foregroundStyle(.white)
                    .background(isInputValid ? Color(.accent) : Color(.accent).opacity(0.4))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(isSaving || !isInputValid)

                Spacer(minLength: 20)
            }
            .padding(.horizontal, 20)
        }
        .background(Color(.backgroundPrimary))
        .navigationTitle("Log Progress")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if sessionID != nil {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Discard") { onDiscard?() ?? onDismiss() }
                        .foregroundStyle(.secondary)
                }
            }
        }
        .task {
            await loadUnitPreference()
        }
        .onAppear {
            if let numberOfPages {
                totalPagesText = "\(numberOfPages)"
            }
        }
    }

    // MARK: - Unit Icon Button

    private func unitIconButton(unit: ProgressUnit, icon: String) -> some View {
        let isSelected = progressUnit == unit
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                progressUnit = unit
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(isSelected ? Color(.accent) : Color(.textTertiary))
                .frame(width: 36, height: 36)
                .background(isSelected ? Color(.accent).opacity(0.12) : Color(.backgroundTertiary))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Validation

    private var isInputValid: Bool {
        switch progressUnit {
        case .pages:
            guard let page = Int(pageText), page >= 0 else { return false }
            return true
        case .percent:
            guard let pct = Double(percentText), pct >= 0, pct <= 100 else { return false }
            return true
        }
    }

    // MARK: - Computed progress values

    private var progressValue: Double {
        switch progressUnit {
        case .pages:
            return Double(Int(pageText) ?? 0)
        case .percent:
            return Double(percentText) ?? 0
        }
    }

    private var resolvedTotalPages: Int? {
        if let parsed = Int(totalPagesText), parsed > 0 {
            return parsed
        }
        return numberOfPages
    }

    private var progressMax: Double {
        switch progressUnit {
        case .pages:
            return Double(resolvedTotalPages ?? Int(pageText) ?? 1)
        case .percent:
            return 100.0
        }
    }

    private var fraction: Double {
        guard progressMax > 0 else { return 0 }
        return min(max(progressValue / progressMax, 0), 1)
    }

    // MARK: - Load unit preference from most recent event

    private func loadUnitPreference() async {
        guard !didLoadPreference,
              let userID = authViewModel.user?.id,
              let bookID else { return }
        didLoadPreference = true

        do {
            if let recent = try await sessionService.fetchMostRecentEvent(userID: userID, bookID: bookID) {
                progressUnit = recent.progressUnit == "percent" ? .percent : .pages
            }
        } catch {
            print("[LogProgressView] Failed to load unit preference: \(error)")
        }
    }

    // MARK: - Save

    private func save() async {
        guard let userID = authViewModel.user?.id else {
            onDismiss()
            return
        }

        isSaving = true
        defer { isSaving = false }

        let unitString = progressUnit == .pages ? "page" : "percent"
        let pVal = progressValue
        let pMax = progressMax

        do {
            // 1. Finalize reading session if timer was used
            if let sid = sessionID {
                try await sessionService.finalizeSession(
                    id: sid,
                    finishedAt: Date(),
                    durationSeconds: sessionDurationSeconds
                )
            }

            // 2. Create reading event (always — with or without a session)
            var savedEventID: UUID?
            if let bookID {
                savedEventID = try await sessionService.insertReadingEvent(
                    userID: userID,
                    bookID: bookID,
                    progressUnit: unitString,
                    progressValue: pVal,
                    progressMax: pMax,
                    sessionID: sessionID,
                    source: sessionID != nil ? "session" : "manual"
                )
            }

            // 3. Update shelf_books progress
            let effectiveTotalPages = resolvedTotalPages ?? numberOfPages
            if let bookID {
                if progressUnit == .pages, let page = Int(pageText) {
                    try await userBookService.updateProgress(
                        currentPage: page,
                        bookID: bookID,
                        userID: userID,
                        numberOfPages: effectiveTotalPages
                    )
                } else if progressUnit == .percent {
                    let equivalentPage: Int
                    if let effectiveTotalPages, effectiveTotalPages > 0 {
                        equivalentPage = Int(round(fraction * Double(effectiveTotalPages)))
                    } else {
                        equivalentPage = Int(round(fraction * 100))
                    }
                    try await userBookService.updateProgress(
                        currentPage: equivalentPage,
                        bookID: bookID,
                        userID: userID,
                        numberOfPages: effectiveTotalPages
                    )
                }
            }

            // 4. Create post if sharing
            let trimmedContent = postContent.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasContent = !trimmedContent.isEmpty
            let isFinished = fraction >= 1.0

            if isFinished {
                if shareAsPost {
                    _ = try await postService.createPost(
                        userID: userID,
                        type: .finishedReading,
                        bookID: bookID,
                        readingEventID: savedEventID,
                        content: hasContent ? trimmedContent : nil
                    )
                }

                if let bookID {
                    try await userBookService.updateStatus(
                        .read,
                        bookID: bookID,
                        userID: userID
                    )
                }
            } else if shareAsPost && (hasContent || fraction > 0) {
                _ = try await postService.createPost(
                    userID: userID,
                    type: .progressUpdate,
                    bookID: bookID,
                    readingEventID: savedEventID,
                    content: hasContent ? trimmedContent : nil
                )
            }
        } catch {
            print("[LogProgressView] Save failed: \(error)")
        }

        onDismiss()
    }
}
