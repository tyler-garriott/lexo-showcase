//
//  CachedAsyncImage.swift
//  lexo
//

import SwiftUI

/// A drop-in replacement for `AsyncImage` that uses the shared `ImageCache`.
/// Already-cached images appear on the first frame with no flash.
struct CachedAsyncImage<Content: View>: View {
    let url: URL?
    @ViewBuilder let content: (Image?) -> Content

    @State private var image: Image?
    @State private var loaded = false

    var body: some View {
        content(image)
            .onAppear {
                // Synchronous cache check — renders instantly if cached
                if !loaded, let url, let cached = ImageCache.shared.cachedImage(for: url) {
                    image = Image(uiImage: cached)
                    loaded = true
                }
            }
            .task(id: url) {
                // Reset when URL changes so a new fetch can occur
                if loaded {
                    loaded = false
                    image = nil
                }
                guard let url else { return }
                if let uiImage = await ImageCache.shared.image(for: url) {
                    image = Image(uiImage: uiImage)
                }
                loaded = true
            }
    }
}
