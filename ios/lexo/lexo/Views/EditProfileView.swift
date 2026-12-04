//
//  EditProfileView.swift
//  lexo
//
//  Created by Cheyenne Hooper on 4/7/26.
//

import SwiftUI
import PhotosUI

struct EditProfileView: View {
    let profile: DatabaseProfile
    let onSave: () async -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var displayName: String = ""
    @State private var bio: String = ""

    @State private var avatarItem: PhotosPickerItem?
    @State private var avatarImage: UIImage?

    @State private var headerItem: PhotosPickerItem?
    @State private var headerImage: UIImage?

    @State private var isSaving = false
    @State private var errorMessage: String?

    private let profileService = SupabaseProfileService()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {

                    // MARK: - Header banner
                    ZStack(alignment: .bottomTrailing) {
                        if let headerImage {
                            Color.clear
                                .aspectRatio(3/1, contentMode: .fit)
                                .overlay(
                                    Image(uiImage: headerImage)
                                        .resizable().scaledToFill()
                                )
                                .clipped()
                        } else if let headerURL = profile.headerURL,
                                  let url = URL(string: headerURL) {
                            AsyncImage(url: url) { phase in
                                switch phase {
                                case .success(let image):
                                    Color.clear
                                        .aspectRatio(3/1, contentMode: .fit)
                                        .overlay(
                                            image.resizable().scaledToFill()
                                        )
                                        .clipped()
                                default:
                                    headerPlaceholder
                                }
                            }
                        } else {
                            headerPlaceholder
                        }

                        PhotosPicker(selection: $headerItem, matching: .images) {
                            Image(systemName: "camera.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(8)
                                .background(Circle().fill(.black.opacity(0.5)))
                        }
                        .padding(10)
                    }

                    // MARK: - Avatar
                    ZStack(alignment: .bottomTrailing) {
                        if let avatarImage {
                            Image(uiImage: avatarImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 76, height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(.backgroundPrimary, lineWidth: 4)
                                )
                        } else if let avatarURL = profile.avatarURL,
                                  let url = URL(string: avatarURL) {
                            AsyncImage(url: url) { phase in
                                switch phase {
                                case .success(let image):
                                    image
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 76, height: 76)
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                default:
                                    avatarPlaceholder
                                }
                            }
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(.backgroundPrimary, lineWidth: 4)
                            )
                        } else {
                            avatarPlaceholder
                        }

                        PhotosPicker(selection: $avatarItem, matching: .images) {
                            Image(systemName: "camera.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(6)
                                .background(Circle().fill(.black.opacity(0.5)))
                        }
                        .offset(x: 4, y: 4)
                    }
                    .padding(.leading, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .offset(y: -38)
                    .padding(.bottom, -30)

                    // MARK: - Fields
                    VStack(spacing: 20) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Display Name")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                            TextField("Display Name", text: $displayName)
                                .font(.system(size: 16, design: .rounded))
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color(.secondarySystemFill))
                                )
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Username")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                            Text("@\(profile.username)")
                                .font(.system(size: 16, design: .rounded))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color(.tertiarySystemFill))
                                )
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Bio")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                            TextField("Write something about yourself...", text: $bio, axis: .vertical)
                                .font(.system(size: 16, design: .rounded))
                                .lineLimit(4...6)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color(.secondarySystemFill))
                                )
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.system(size: 13, design: .rounded))
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 32)
                }
            }
            .background(.backgroundPrimary)
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .font(.system(size: 16, design: .rounded))
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Save") {
                            Task { await save() }
                        }
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                    }
                }
            }
            .onAppear {
                displayName = profile.displayName ?? ""
                bio = profile.bio ?? ""
            }
            .onChange(of: avatarItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: data) {
                        avatarImage = uiImage
                    }
                }
            }
            .onChange(of: headerItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: data) {
                        headerImage = uiImage
                    }
                }
            }
        }
    }

    private var headerPlaceholder: some View {
        Color(red: 0.6, green: 0.5, blue: 0.8).opacity(0.4)
            .aspectRatio(3/1, contentMode: .fit)
    }

    private var avatarPlaceholder: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(red: 0.6, green: 0.5, blue: 0.8))
            .frame(width: 76, height: 76)
            .overlay(
                Text(profile.username.prefix(1).uppercased())
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(.backgroundPrimary, lineWidth: 4)
            )
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            var newAvatarURL: String?
            var newHeaderURL: String?

            if let avatarImage,
               let jpegData = avatarImage.jpegData(compressionQuality: 0.8) {
                let path = "avatars/\(profile.id.uuidString).jpg"
                newAvatarURL = try await profileService.uploadImage(imageData: jpegData, path: path)
            }

            if let headerImage,
               let jpegData = headerImage.jpegData(compressionQuality: 0.8) {
                let path = "headers/\(profile.id.uuidString).jpg"
                newHeaderURL = try await profileService.uploadImage(imageData: jpegData, path: path)
            }

            let update = ProfileUpdate(
                displayName: displayName.isEmpty ? nil : displayName,
                bio: bio.isEmpty ? nil : bio,
                avatarURL: newAvatarURL ?? profile.avatarURL,
                headerURL: newHeaderURL ?? profile.headerURL
            )

            try await profileService.updateProfile(userID: profile.id, update: update)
            await onSave()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
