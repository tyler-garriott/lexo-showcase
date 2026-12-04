//
//  ManageListsSheet.swift
//  lexo
//
//  Created by Tyler Garriott on 3/16/26.
//

import SwiftUI
import Auth

struct ManageListsSheet: View {
    let book: OpenLibraryBook
    @Binding var savedBook: SavedBook?
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(LibraryViewModel.self) private var libraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ManageListsViewModel

    init(book: OpenLibraryBook, savedBook: Binding<SavedBook?>) {
        self.book = book
        _savedBook = savedBook
        // Repository will be set up from the environment in .task
        _viewModel = State(
            wrappedValue: ManageListsViewModel(
                bookID: book.id,
                repository: LocalListRepository.shared,
                openLibraryBook: book
            )
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    listsSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .background(.backgroundPrimary)
            .navigationTitle("Lists")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                }
            }
            .task {
                // Use the repository from LibraryViewModel now that environment is available
                viewModel.updateRepository(libraryViewModel.repository)
                await viewModel.load()
            }
            .alert("Error", isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { _ in viewModel.errorMessage = nil }
            )) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .glassEffect()
    }

    // MARK: - Lists Section

    private var listsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lists")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            if viewModel.customLists.isEmpty {
                Text("No custom lists yet.")
                    .font(.system(size: 14, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
            } else {
                customListRows
            }

            newListField
        }
    }

    private var customListRows: some View {
        VStack(spacing: 0) {
            ForEach(viewModel.customLists) { list in
                let isMember = viewModel.listState.customListIDs.contains(list.id)
                Button {
                    Task { await viewModel.toggleCustomList(list.id) }
                } label: {
                    HStack {
                        Image(systemName: isMember ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18))
                            .foregroundStyle(isMember ? AnyShapeStyle(Color.accent) : AnyShapeStyle(.tertiary))

                        Text(list.name)
                            .font(.system(size: 15, design: .rounded))
                            .foregroundStyle(.primary)

                        Spacer()
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var newListField: some View {
        HStack(spacing: 10) {
            TextField("New list name…", text: $viewModel.newListName)
                .font(.system(size: 14, design: .rounded))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color(.backgroundSecondary))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            Button {
                Task {
                    await viewModel.createListAndAddCurrentBook()
                    await libraryViewModel.refreshCustomLists()
                }
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(.accent)
            }
            .disabled(viewModel.newListName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

}
