//
//  HardcoverOverlay.swift
//  lexo
//
//  Created by Gavin Picard on 2/13/26.
//

import SwiftUI

/// A realistic hardcover book overlay inspired by Apple Books.
/// Layers a spine crease gradient (fading toward the bottom to match
/// a top-left light source) with a diagonal lighting wash that
/// brightens the top-left and darkens the bottom-right.
struct HardcoverOverlay: View {
    var body: some View {
        ZStack {
            // 1. Spine crease / binding — Apple Books-style horizontal
            //    gradient, masked so highlights fade toward the bottom
            //    (light source is upper-left).
            spineGradient
                .mask(spineFadeMask)

            // 2. Directional lighting — subtle diagonal gradient that
            //    adds a highlight to the top-left area and a shadow
            //    to the bottom-right.
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(0.03), location: 0.0),
                    .init(color: .black.opacity(0.10), location: 1.0),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // 3. Top edge highlight — feathered inward from the top.
            VStack(spacing: 0) {
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.40), location: 0.0),
                        .init(color: .white.opacity(0.06), location: 0.2),
                        .init(color: .clear, location: 0.3),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 3)
                Spacer()
            }

            // 3b. Right edge highlight — feathered inward from the
            //     right, fading vertically so it's strongest at top.
            HStack(spacing: 0) {
                Spacer()
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.3), location: 0.0),
                        .init(color: .white.opacity(0.05), location: 0.1),
                        .init(color: .clear, location: 0.3),
                    ],
                    startPoint: .trailing,
                    endPoint: .leading
                )
                .frame(width: 3)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .white, location: 0.0),
                            .init(color: .white.opacity(0.3), location: 0.4),
                            .init(color: .clear, location: 0.7),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }

            // 4. Bottom + right edge darkening — thin shadow along
            //    the bottom and right edges, away from the light.
            VStack(spacing: 0) {
                Spacer()
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black.opacity(0.15), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 3)
            }

            HStack(spacing: 0) {
                Spacer()
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black.opacity(0.12), location: 1.0),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 2)
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Spine Gradient

    /// Horizontal gradient with tightly clustered stops in the first ~5%
    /// that simulate the spine crease, catchlight, and secondary highlight.
    private var spineGradient: some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0.02), location: 0.0),
                .init(color: .black.opacity(0.06), location: 0.009),
                .init(color: .white.opacity(0.50), location: 0.012),
                .init(color: .white.opacity(0.30), location: 0.016),
                .init(color: .white.opacity(0.20), location: 0.017),
                .init(color: .white.opacity(0.20), location: 0.018),
                .init(color: .white.opacity(0.10), location: 0.036),
                .init(color: .black.opacity(0.1), location: 0.036),
                .init(color: .black.opacity(0.1), location: 0.042),
                .init(color: .white.opacity(0.30), location: 0.058),
                .init(color: .white.opacity(0.1), location: 0.064),
                .init(color: Color(white: 0.96).opacity(0.10), location: 0.065),
                .init(color: Color(white: 0.96).opacity(0.10), location: 0.99),
                .init(color: Color(white: 0.56).opacity(0.20), location: 1.0),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    // MARK: - Spine Fade Mask

    /// Vertical mask: fully opaque at top, fading to ~40% at the bottom.
    /// This makes the spine highlights strongest where the light hits
    /// (top) and subtler toward the bottom, matching the top-left
    /// light direction.
    private var spineFadeMask: some View {
        LinearGradient(
            stops: [
                .init(color: .white, location: 0.0),
                .init(color: .white, location: 0.3),
                .init(color: .white.opacity(0.4), location: 1.0),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

// Keep the old name available so existing call sites still compile
typealias BookSpineOverlay = HardcoverOverlay
#Preview {
    Image(.cover)
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(height: 300)
        .overlay { HardcoverOverlay() }
        .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
        .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground).opacity(0.1))
        .background(.black)
}

