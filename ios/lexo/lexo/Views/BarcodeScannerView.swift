//
//  BarcodeScannerView.swift
//  lexo
//
//  Camera-based ISBN barcode scanner using VisionKit.
//  Top half: live camera. Bottom half: scanned book cards.
//

import SwiftUI
import Vision
import VisionKit

// MARK: - Full-Screen Scanner View

struct BarcodeScannerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LibraryViewModel.self) private var libraryViewModel

    @State private var scannedBooks: [OpenLibraryBook] = []
    @State private var scannedISBNs: Set<String> = []
    @State private var loadingISBNs: Set<String> = []
    @State private var failedISBNs: Set<String> = []
    @State private var showScannedBooks = true

    var body: some View {
        ZStack(alignment: .top) {
            // Camera fills the entire screen
            if DataScannerViewController.isSupported &&
               DataScannerViewController.isAvailable {
                DataScannerRepresentable(onBarcodeFound: handleBarcode)
                    .ignoresSafeArea()
            } else {
                ContentUnavailableView(
                    "Scanner Unavailable",
                    systemImage: "barcode.viewfinder",
                    description: Text("This device does not support barcode scanning.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
            }

            // Top bar with close and scanned-books buttons
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .glassEffect(.regular, in: Circle())
                }
                .tint(.textPrimary)

                Spacer()

                Button {
                    showScannedBooks = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "books.vertical")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Scanned")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                        if !scannedBooks.isEmpty || !loadingISBNs.isEmpty {
                            Text("\(scannedBooks.count + loadingISBNs.count)")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                        }
                    }
                    .tint(.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassEffect(.regular, in: Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            // Instruction pill centered
            VStack {
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 13, weight: .medium))
                    Text("Point at an ISBN barcode")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .glassEffect(.clear, in: Capsule())
                .padding(.bottom, 40)
            }
            .allowsHitTesting(false)
        }
        .statusBarHidden()
        .sheet(isPresented: $showScannedBooks) {
            ScannedBooksSheet(
                scannedBooks: $scannedBooks,
                scannedISBNs: $scannedISBNs,
                loadingISBNs: $loadingISBNs
            )
            .presentationDetents([.fraction(0.4), .large])
            .presentationDragIndicator(.visible)
            .presentationBackgroundInteraction(.enabled)
        }
        .onChange(of: scannedBooks.count) { oldCount, newCount in
            // Auto-show the sheet when the first book is scanned
            if oldCount == 0 && newCount > 0 && !showScannedBooks {
                showScannedBooks = true
            }
        }
        .onChange(of: loadingISBNs.count) { oldCount, newCount in
            // Also show when first ISBN starts loading
            if oldCount == 0 && newCount > 0 && !showScannedBooks && scannedBooks.isEmpty {
                showScannedBooks = true
            }
        }
    }

    // MARK: - Actions

    private func handleBarcode(_ isbn: String) {
        guard !scannedISBNs.contains(isbn) else { return }
        scannedISBNs.insert(isbn)

        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()

        loadingISBNs.insert(isbn)

        Task {
            do {
                if let book = try await OpenLibraryService.lookupISBN(isbn) {
                    scannedBooks.insert(book, at: 0)
                } else {
                    failedISBNs.insert(isbn)
                }
            } catch {
                failedISBNs.insert(isbn)
            }
            loadingISBNs.remove(isbn)
        }
    }
}

// MARK: - Scanned Books Sheet

private struct ScannedBooksSheet: View {
    @Binding var scannedBooks: [OpenLibraryBook]
    @Binding var scannedISBNs: Set<String>
    @Binding var loadingISBNs: Set<String>
    @Environment(LibraryViewModel.self) private var libraryViewModel

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                if scannedBooks.isEmpty && loadingISBNs.isEmpty {
                    emptyState
                } else {
                    booksList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Scanned Books")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "book.closed")
                .font(.system(size: 28))
                .foregroundStyle(.tertiary)
            Text("Scan a book to get started")
                .font(.system(size: 14, design: .rounded))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var booksList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                // Loading placeholders
                ForEach(Array(loadingISBNs), id: \.self) { isbn in
                    loadingCard(isbn: isbn)
                }

                // Scanned book cards
                ForEach(scannedBooks) { book in
                    scannedBookCard(book: book)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    // MARK: - Book Card

    private func scannedBookCard(book: OpenLibraryBook) -> some View {
        let saved = libraryViewModel.savedBook(for: book.key)

        return HStack(spacing: 12) {
            BookCoverView(
                source: book.coverI.map { .id($0) },
                title: book.title,
                author: book.author,
                size: .medium,
                width: 48,
                maxHeight: 72,
                showOverlay: false,
                showShadow: false
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(book.title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .lineLimit(2)

                Text(book.authorsDisplay)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if let year = book.firstPublishYear {
                    Text(String(year))
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                Button {
                    removeScannedBook(book)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(.quaternary, in: Circle())
                }
                .buttonStyle(.plain)

                if let saved {
                    Menu {
                        ForEach(ReadingStatus.shelves, id: \.self) { status in
                            if status != saved.status {
                                Button {
                                    Task { try? await libraryViewModel.setShelf(book, status: status) }
                                } label: {
                                    Label(status.label, systemImage: status.icon)
                                }
                            }
                        }

                        Divider()

                        Button(role: .destructive) {
                            Task { try? await libraryViewModel.removeFromShelf(bookKey: book.key) }
                        } label: {
                            Label("Remove from Library", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: saved.status.icon)
                            .font(.system(size: 28))
                            .foregroundStyle(.accent)
                    }
                } else {
                    shelfMenu(for: book)
                }
            }
        }
        .padding(12)
        .glassEffect(in: .rect(cornerRadius: 12))
    }

    private func shelfMenu(for book: OpenLibraryBook) -> some View {
        Menu {
            ForEach(ReadingStatus.shelves, id: \.self) { status in
                Button {
                    Task { try? await libraryViewModel.setShelf(book, status: status) }
                } label: {
                    Label(status.label, systemImage: status.icon)
                }
            }
        } label: {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 28))
                .foregroundStyle(.accent)
        }
    }

    private func loadingCard(isbn: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(.quaternary)
                .frame(width: 48, height: 72)

            VStack(alignment: .leading, spacing: 4) {
                Text("Looking up ISBN…")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.secondary)
                Text(isbn)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            ProgressView()
                .controlSize(.small)
        }
        .padding(12)
        .glassEffect(in: .rect(cornerRadius: 12))
    }

    // MARK: - Actions

    private func removeScannedBook(_ book: OpenLibraryBook) {
        withAnimation {
            scannedBooks.removeAll { $0.id == book.id }
        }
        if let isbn = book.isbn?.first {
            scannedISBNs.remove(isbn)
        }
    }
}

// MARK: - UIViewControllerRepresentable

private struct DataScannerRepresentable: UIViewControllerRepresentable {
    let onBarcodeFound: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [
                .barcode(symbologies: [.ean13, .ean8])
            ],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ uiViewController: DataScannerViewController, coordinator: Coordinator) {
        uiViewController.stopScanning()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onBarcodeFound: onBarcodeFound)
    }

    class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onBarcodeFound: (String) -> Void
        private var reportedISBNs: Set<String> = []

        init(onBarcodeFound: @escaping (String) -> Void) {
            self.onBarcodeFound = onBarcodeFound
        }

        func dataScanner(_ dataScanner: DataScannerViewController,
                         didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item,
                   let payload = barcode.payloadStringValue,
                   Self.isValidISBN(payload),
                   !reportedISBNs.contains(payload) {
                    reportedISBNs.insert(payload)
                    Task { @MainActor in
                        onBarcodeFound(payload)
                    }
                }
            }
        }

        /// ISBN-13 starts with 978/979 and is 13 digits. ISBN-10 is 10 digits.
        static func isValidISBN(_ value: String) -> Bool {
            let stripped = value.replacingOccurrences(of: "-", with: "")
            if stripped.count == 13, stripped.allSatisfy(\.isNumber) {
                return stripped.hasPrefix("978") || stripped.hasPrefix("979")
            }
            if stripped.count == 10 {
                let body = stripped.dropLast()
                let check = stripped.last!
                return body.allSatisfy(\.isNumber) && (check.isNumber || check == "X")
            }
            return false
        }
    }
}
