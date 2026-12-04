//
//  GoalEditorSheet.swift
//  lexo
//
//  A half-sheet that edits exactly one goal at a time. Reached from:
//    - Tapping either progress ring on ProfileView
//    - Tapping "Reading Goals" in the profile menu (future: the menu
//      destination can open this twice in succession, or present a
//      small screen that routes to this sheet)
//
//  Keeping it one sheet per goal (rather than a combined editor) makes
//  the control simpler — a single value, a clear commit action, no
//  chance of the user half-filling both fields and getting confused.
//

import SwiftUI

/// Which goal the sheet is editing. `Identifiable` conformance lets us
/// drive `.sheet(item:)` in the parent — SwiftUI only presents the
/// sheet when this is non-nil.
enum GoalKind: String, Identifiable {
    case daily
    case yearly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: return "Daily Minutes Goal"
        case .yearly: return "Yearly Books Goal"
        }
    }

    var blurb: String {
        switch self {
        case .daily:
            return "How many minutes do you want to read each day?"
        case .yearly:
            return "How many books do you want to finish this year?"
        }
    }

    var unitLabel: String {
        switch self {
        case .daily: return "minutes / day"
        case .yearly: return "books / year"
        }
    }
}

struct GoalEditorSheet: View {
    let kind: GoalKind
    let goals: ProfileGoals
    let userID: UUID
    /// Called with the new goals object after a successful save.
    let onSave: (ProfileGoals) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var value: Int = 0
    @State private var isSaving = false
    @State private var errorMessage: String?

    private let goalsService = ProfileGoalsService()

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                VStack(spacing: 8) {
                    Text(kind.blurb)
                        .font(.system(size: 15, design: .rounded))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                // Big central number + Stepper. The Stepper itself
                // stays compact; the number above it is the "hero" of
                // the sheet.
                VStack(spacing: 12) {
                    Text("\(value)")
                        .font(.custom("AveriaSerifLibre-Bold", size: 72))
                        .foregroundStyle(Color.primary)
                        .contentTransition(.numericText())

                    Text(kind.unitLabel)
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(.secondary)

                    Stepper("Adjust", value: $value, in: range, step: step)
                        .labelsHidden()
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(.secondarySystemFill))
                )
                .padding(.horizontal, 20)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }

                Spacer(minLength: 0)

                Button {
                    Task { await save() }
                } label: {
                    HStack {
                        if isSaving { ProgressView().tint(.white) }
                        Text(isSaving ? "Saving..." : "Save")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Capsule().fill(Color.accentColor))
                    .foregroundStyle(Color.white)
                }
                .disabled(isSaving)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            .padding(.top, 24)
            .background(Color.backgroundPrimary)
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear { seedInitialValue() }
    }

    // MARK: - Derived

    private var range: ClosedRange<Int> {
        switch kind {
        case .daily: return ProfileGoals.dailyMinutesRange
        case .yearly: return ProfileGoals.yearlyBooksRange
        }
    }

    private var step: Int {
        switch kind {
        case .daily: return 5
        case .yearly: return 1
        }
    }

    private func seedInitialValue() {
        switch kind {
        case .daily:
            value = goals.dailyMinuteGoal
        case .yearly:
            value = goals.yearlyBookGoal ?? ProfileGoals.defaultYearlyBooks
        }
    }

    // MARK: - Save

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            var updated = goals
            switch kind {
            case .daily:
                try await goalsService.updateDailyMinuteGoal(value, userID: userID)
                updated.dailyMinuteGoal = value
            case .yearly:
                try await goalsService.updateYearlyBookGoal(value, userID: userID)
                updated.yearlyBookGoal = value
                updated.yearlyBookGoalYear = Calendar.current.component(.year, from: Date())
            }
            onSave(updated)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
