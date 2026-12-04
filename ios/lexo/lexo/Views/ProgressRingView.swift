//
//  ProgressRingView.swift
//  lexo
//
//  Reusable circular progress indicator.
//
//  Design choices:
//    - Built on `Circle().trim(...)` rather than `Canvas` because
//      SwiftUI gives us free animation on trim, free high-DPI rendering,
//      and the code stays readable to someone new to SwiftUI.
//    - The track (background arc) and the progress arc share geometry
//      so the stroke widths and caps always match.
//    - Centered content is a generic `Label` closure so callers can put
//      whatever they want in the middle — number, percent, icon, a
//      "Set Goal" prompt, etc. That keeps the ring dumb and composable.
//
//  Usage:
//    ProgressRingView(progress: 0.42) {
//        VStack { Text("24"); Text("of 60 min") }
//    }
//

import SwiftUI

struct ProgressRingView<Label: View>: View {
    /// 0.0 ... 1.0+  — values > 1 clamp visually to a full ring.
    let progress: Double
    var lineWidth: CGFloat = 12
    var trackColor: Color = Color(.secondarySystemFill)
    var progressColor: Color = .accent
    @ViewBuilder var label: () -> Label

    private var clamped: Double { min(max(progress, 0), 1) }

    var body: some View {
        ZStack {
            // Track (full circle behind the progress arc)
            Circle()
                .stroke(trackColor, style: StrokeStyle(lineWidth: lineWidth))

            // Progress arc. `.trim(from:to:)` on a Circle draws a
            // portion; rotating -90° puts 0% at the top instead of
            // the right. `.round` line cap keeps the edges soft.
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(
                    progressColor,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.85), value: clamped)

            label()
                .padding(lineWidth + 4)   // keep content clear of the stroke
                .multilineTextAlignment(.center)
        }
    }
}

// MARK: - Preview

#Preview("Ring states") {
    VStack(spacing: 32) {
        ProgressRingView(progress: 0.0) {
            Text("0").font(.system(size: 28, weight: .bold, design: .rounded))
        }
        .frame(width: 140, height: 140)

        ProgressRingView(progress: 0.42) {
            VStack(spacing: 2) {
                Text("25").font(.system(size: 28, weight: .bold, design: .rounded))
                Text("of 60 min").font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 140, height: 140)

        ProgressRingView(progress: 1.2) {
            Image(systemName: "checkmark")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.accent)
        }
        .frame(width: 140, height: 140)
    }
    .padding()
    .background(Color(.backgroundPrimary))
}
