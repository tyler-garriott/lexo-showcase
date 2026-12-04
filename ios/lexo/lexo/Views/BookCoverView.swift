//
//  BookCoverView.swift
//  lexo
//
//  Unified book cover view that handles loading, caching, progressive
//  placeholders, fallback, and the hardcover overlay.
//

import SwiftUI

struct BookCoverView: View {
    let source: CoverSource?
    let title: String
    let author: String
    let size: CoverSize
    let width: CGFloat
    var maxHeight: CGFloat? = nil
    /// When set, the outer frame stays at the full bounding box
    /// (width × maxHeight) and the image aligns within it.
    /// When nil, the frame shrink-wraps to the fitted image.
    var alignment: Alignment? = nil
    var showOverlay: Bool = true
    var cornerRadius: CGFloat = 2
    var showShadow: Bool = true
    var onImageLoaded: ((UIImage) -> Void)? = nil

    @State private var loadedImage: Image?
    @State private var placeholderImage: Image?
    @State private var imageAspectRatio: CGFloat?
    @State private var hasLoaded = false

    /// Fit the image within the bounding box (width × maxHeight).
    private var fittedSize: CGSize {
        let ratio = imageAspectRatio ?? (2.0 / 3.0) // width / height
        let maxH = maxHeight ?? (width / ratio)

        // Start by filling the width
        var w = width
        var h = w / ratio

        // If that exceeds maxHeight, constrain by height instead
        if h > maxH {
            h = maxH
            w = h * ratio
        }

        return CGSize(width: w, height: h)
    }

    /// The best available cover image for the blurred glow background.
    /// Prefers a cached medium-res version to avoid blurring a huge image.
    private var glowImage: Image? {
        if case .id(let coverID) = source {
            if let mediumURL = CoverURLHelper.url(for: coverID, size: .medium),
               let cached = ImageCache.shared.cachedImage(for: mediumURL) {
                return Image(uiImage: cached)
            }
        }
        return loadedImage ?? placeholderImage
    }

    var body: some View {
        let fitted = fittedSize

        // The image with its overlay, sized to the fitted dimensions
        let cover = coverContent
            .frame(width: fitted.width, height: fitted.height)
            .overlay {
                if showOverlay {
                    HardcoverOverlay()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .background {
                if showShadow, let glowImage {
                    glowImage
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: fitted.width, height: fitted.height)
                        .blur(radius: 8)
                        .opacity(0.12)
                        .offset(y: 4)
                        .scaleEffect(1.05)
                }
            }
            .shadow(color: .black.opacity(showShadow ? 0.15 : 0), radius: 4, x: 0, y: 3)

        // If alignment is set, place the cover inside the full bounding box
        if let alignment {
            cover
                .frame(width: width, height: maxHeight, alignment: alignment)
                .onAppear { synchronousCacheCheck() }
                .task(id: resolvedURL) { await loadImage() }
        } else {
            cover
                .onAppear { synchronousCacheCheck() }
                .task(id: resolvedURL) { await loadImage() }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var coverContent: some View {
        if let loadedImage {
            loadedImage
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else if let placeholderImage {
            placeholderImage
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            DefaultBookCover(title: title, author: author)
        }
    }

    // MARK: - URL Resolution

    private var resolvedURL: URL? {
        switch source {
        case .id(let coverID):
            return CoverURLHelper.url(for: coverID, size: size)
        case .url(let url):
            return url
        case .image, .none:
            return nil
        }
    }

    // MARK: - Synchronous Cache Check

    private func synchronousCacheCheck() {
        // For .image source, set immediately
        if case .image(let img) = source {
            loadedImage = img
            hasLoaded = true
            return
        }

        // Check if the target URL is already cached
        if let url = resolvedURL,
           let cached = ImageCache.shared.cachedImage(for: url) {
            loadedImage = Image(uiImage: cached)
            imageAspectRatio = cached.size.width / cached.size.height
            hasLoaded = true
            onImageLoaded?(cached)
            return
        }

        // Progressive placeholder: for .id sources requesting .large,
        // check if medium-res is cached
        if case .id(let coverID) = source, size == .large {
            if let mediumURL = CoverURLHelper.url(for: coverID, size: .medium),
               let cached = ImageCache.shared.cachedImage(for: mediumURL) {
                placeholderImage = Image(uiImage: cached)
                imageAspectRatio = cached.size.width / cached.size.height
                onImageLoaded?(cached)
            }
        }
    }

    // MARK: - Async Load

    private func loadImage() async {
        // .image source is handled synchronously
        if case .image = source { return }

        guard let url = resolvedURL else { return }

        // If already loaded in onAppear, skip
        if hasLoaded { return }

        if let uiImage = await ImageCache.shared.image(for: url) {
            loadedImage = Image(uiImage: uiImage)
            imageAspectRatio = uiImage.size.width / uiImage.size.height
            placeholderImage = nil
            onImageLoaded?(uiImage)
        }
        hasLoaded = true
    }
}
