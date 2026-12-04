//
//  ReadingSessionLiveActivity.swift
//  Reading Session
//
//  Created by Tyler Garriott on 2/23/26.
//

import ActivityKit
import WidgetKit
import SwiftUI
import UIKit

struct ReadingSessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ReadingSessionAttributes.self) { context in
            ReadingSessionLiveActivityView(context: context)
                .activityBackgroundTint(Color("BackgroundSecondary"))
                .activitySystemActionForegroundColor(Color("TextPrimary"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    CoverThumbView(filename: context.state.coverFilename)
                        .frame(width: 52, height: 78)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .padding(.leading, 2)
                }

                DynamicIslandExpandedRegion(.center) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(context.state.title)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Text(context.state.author)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack {
                        Spacer(minLength: 0)

                        SessionTimerText(state: context.state)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(minWidth: 80, alignment: .trailing)

                        Spacer(minLength: 0)
                    }
                    .frame(maxHeight: .infinity, alignment: .center)
                    .padding(.trailing, 2)
                }
            }
            compactLeading: {
                CompactCoverView(
                    smallFilename: context.state.smallCoverFilename,
                    coverFilename: context.state.coverFilename
                )
            } compactTrailing: {
                SessionTimerText(state: context.state)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 48, alignment: .trailing)
            } minimal: {
                CompactCoverView(
                    smallFilename: context.state.smallCoverFilename,
                    coverFilename: context.state.coverFilename
                )
            }
            .keylineTint(Color("Accent"))
        }
    }
}

private struct ReadingSessionLiveActivityView: View {
    let context: ActivityViewContext<ReadingSessionAttributes>
    @Environment(\.colorScheme) private var colorScheme

    private let appGroupID = AppConstants.appGroupID

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color("BackgroundSecondary"))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color("BackgroundTertiary"), lineWidth: 1)
                )

            VStack(spacing: 12) {
                HStack(spacing: 16) {
                    CoverLargeView(filename: context.state.coverFilename, appGroupID: appGroupID)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(context.state.title)
                            .font(.system(.title3, design: .default).weight(.semibold))
                            .foregroundStyle(colorScheme == .light ? .black : .white)
                            .lineLimit(2)

                        Text(context.state.author)
                            .font(.subheadline)
                            .foregroundStyle(colorScheme == .light ? Color.black.opacity(0.7) : Color.white.opacity(0.7))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 0)

                    SessionTimerText(state: context.state)
                        .font(.system(.title, design: .rounded).weight(.bold))
                        .foregroundStyle(.primary)
                        .frame(width: 90, alignment: .trailing)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
        }
    }
}

private struct SessionTimerText: View {
    let state: ReadingSessionAttributes.ContentState

    var body: some View {
        Group {
            if state.isPaused {
                Text(formatElapsed(state.elapsedDuration))
            } else {
                Text(state.startDate, style: .timer)
            }
        }
        .monospacedDigit()
    }
}

private func formatElapsed(_ duration: TimeInterval) -> String {
    let elapsed = Int(duration)
    let hours = elapsed / 3600
    let minutes = (elapsed % 3600) / 60
    let seconds = elapsed % 60
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, minutes, seconds)
    }
    return String(format: "%02d:%02d", minutes, seconds)
}

private struct CompactCoverView: View {
    let smallFilename: String?
    let coverFilename: String?

    private let appGroupID = AppConstants.appGroupID

    var body: some View {
        if let uiImage = loadImage(filename: smallFilename, appGroupID: appGroupID)
            ?? loadImage(filename: coverFilename, appGroupID: appGroupID) {
            Image(uiImage: uiImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        } else {
            Image(systemName: "book.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .imageScale(.small)
                .accessibilityHidden(true)
        }
    }
}

private struct CoverLargeView: View {
    let filename: String?
    let appGroupID: String

    var body: some View {
        if let uiImage = loadImage(filename: filename, appGroupID: appGroupID) {
            Image(uiImage: uiImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 72, height: 108)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color("BackgroundTertiary"))
                .frame(width: 72, height: 108)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color("BackgroundTertiary"), lineWidth: 1)
                )
                .overlay(
                    Image(systemName: "book.closed.fill")
                        .foregroundStyle(Color("TextTertiary"))
                )
        }
    }
}

private struct CoverThumbView: View {
    let filename: String?

    private let appGroupID = AppConstants.appGroupID

    var body: some View {
        Group {
            if let uiImage = loadImage(filename: filename, appGroupID: appGroupID) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color("BackgroundTertiary"))

                    Image(uiImage: uiImage)
                        .renderingMode(.original)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .widgetAccentable(false)
                }
            } else {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color("BackgroundTertiary"))
                    .overlay(
                        Image(systemName: "book.fill")
                            .foregroundStyle(Color("TextSecondary"))
                    )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .compositingGroup()
    }
}

private func loadImage(filename: String?, appGroupID: String) -> UIImage? {
    guard
        let filename,
        let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    else {
        return nil
    }

    let fileURL = containerURL.appendingPathComponent(filename)
    return UIImage(contentsOfFile: fileURL.path)
}

extension ReadingSessionAttributes {
    fileprivate static var preview: ReadingSessionAttributes {
        ReadingSessionAttributes(bookID: "preview_book")
    }
}

extension ReadingSessionAttributes.ContentState {
    fileprivate static var sample: ReadingSessionAttributes.ContentState {
        ReadingSessionAttributes.ContentState(
            startDate: Date().addingTimeInterval(-15 * 60),
            title: "The Hobbit",
            author: "J.R.R. Tolkien",
            coverFilename: nil,
            smallCoverFilename: nil,
            elapsedDuration: 15 * 60,
            isPaused: false
        )
    }
}

#Preview("Live Activity", as: .content, using: ReadingSessionAttributes.preview) {
    ReadingSessionLiveActivity()
} contentStates: {
    ReadingSessionAttributes.ContentState.sample
}

#Preview("Dynamic Island - Expanded", as: .dynamicIsland(.expanded), using: ReadingSessionAttributes.preview) {
    ReadingSessionLiveActivity()
} contentStates: {
    ReadingSessionAttributes.ContentState.sample
}

#Preview("Dynamic Island - Compact", as: .dynamicIsland(.compact), using: ReadingSessionAttributes.preview) {
    ReadingSessionLiveActivity()
} contentStates: {
    ReadingSessionAttributes.ContentState.sample
}

#Preview("Dynamic Island - Minimal", as: .dynamicIsland(.minimal), using: ReadingSessionAttributes.preview) {
    ReadingSessionLiveActivity()
} contentStates: {
    ReadingSessionAttributes.ContentState.sample
}
