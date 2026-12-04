//
//  DefaultBookCover.swift
//  lexo
//
//  A placeholder book cover with a deterministic color derived from
//  the title, displaying the title and author on a solid background.
//

import SwiftUI

struct DefaultBookCover: View {
    let title: String
    let author: String

    /// Deterministic hue derived from the title string so the same book
    /// always gets the same color, but different books look distinct.
    private var hue: Double {
        let hash = title.utf8.reduce(0) { ($0 &+ UInt64($1)) &* 31 }
        return Double(hash % 360) / 360.0
    }

    private var backgroundColor: Color {
        Color(hue: hue, saturation: 0.45, brightness: 0.40)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                backgroundColor

                VStack(spacing: geo.size.height * 0.04) {
                    Spacer()

                    Text(title)
                        .font(.custom("AveriaSerifLibre-Bold", size: geo.size.width * 0.14))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, geo.size.width * 0.1)

                    Rectangle()
                        .fill(.white.opacity(0.35))
                        .frame(width: geo.size.width * 0.3, height: 1)

                    Text(author)
                        .font(.system(size: geo.size.width * 0.1, weight: .medium, design: .serif))
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, geo.size.width * 0.1)

                    Spacer()
                }
            }
        }
    }
}
