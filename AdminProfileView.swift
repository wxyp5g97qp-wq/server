import SwiftUI
import PhotosUI

struct AdminProfileView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState

    @State private var isEditing = false
    @State private var companyNameDraft: String = ""
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var imageDraftData: Data?

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {

                    Text("Профиль компании")
                        .typography(AppFont.lead1)
                        .foregroundColor(Color("W2"))
                        .padding(.top, 24)

                    // Название
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Название")
                            .typography(AppFont.lead3)
                            .foregroundColor(Color("W2"))

                        TextField("", text: $companyNameDraft)
                            .disabled(!isEditing)
                            .font(AppFont.roll1.font)
                            .foregroundColor(Color("B4"))
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color("W2")))
                    }

                    // Фото
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Фото")
                            .typography(AppFont.lead3)
                            .foregroundColor(Color("W2"))

                        if isEditing {
                            PhotosPicker(
                                selection: $selectedPhoto,
                                matching: .images,
                                photoLibrary: .shared()
                            ) {
                                companyPhotoPreview
                            }
                            .buttonStyle(.plain)
                        } else {
                            companyPhotoPreview
                        }
                    }

                    // Кнопки
                    VStack(spacing: 12) {
                        Button { handleLogout() } label: {
                            Text("Выйти из профиля")
                                .typography(AppFont.roll1)
                                .foregroundColor(Color("W2"))
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Color("B3")))
                        }
                        .buttonStyle(.plain)

                        if isEditing {
                            Button { saveEditing() } label: {
                                Text("Сохранить")
                                    .typography(AppFont.roll1)
                                    .foregroundColor(Color("B4"))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 56)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(Color("W2")))
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button { startEditing() } label: {
                                Text("Изменить данные")
                                    .typography(AppFont.roll1)
                                    .foregroundColor(Color("W2"))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 56)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(Color("B3")))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 6)

                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 20)
            }
        }
        .onAppear {
            companyNameDraft = bookingFlow.companyName
            imageDraftData = nil
        }
        .onChange(of: selectedPhoto) { _, newItem in
            guard let item = newItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    await MainActor.run {
                        imageDraftData = data
                        if !isEditing { isEditing = true }
                    }
                }
            }
        }
    }

    // MARK: - Preview

    private var companyPhotoPreview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Color("B1"))

            // 1) В редактировании: показываем драфт мгновенно
            if isEditing, let data = imageDraftData, let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 120)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            // 2) Серверный URL
            else if let url = resolvedAvatarURL() {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color("B1"))
                            .frame(height: 120)

                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(height: 120)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                    case .failure:
                        noPhotoPlaceholder

                    @unknown default:
                        noPhotoPlaceholder
                    }
                }
            }
            // 3) Нет фото
            else {
                noPhotoPlaceholder
            }
        }
        .frame(height: 120)
    }

    private var noPhotoPlaceholder: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(Color("W2"))
            .frame(height: 120)
            .overlay(
                HStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 18, weight: .medium))
                    Text(isEditing ? "Добавить фото" : "Нет фото")
                        .typography(AppFont.roll1)
                }
                .foregroundColor(Color("B4"))
            )
    }

    private func resolvedAvatarURL() -> URL? {
        guard let raw = bookingFlow.avatarURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty
        else { return nil }

        return APIClient.shared.absoluteURL(from: raw)
    }

    // MARK: - Edit logic

    private func startEditing() {
        companyNameDraft = bookingFlow.companyName
        imageDraftData = nil
        selectedPhoto = nil
        withAnimation { isEditing = true }
    }

    private func saveEditing() {
        let trimmed = companyNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? "VBunker31" : trimmed

        Task { @MainActor in
            await bookingFlow.saveCompanyProfileToServer(
                companyName: name,
                avatarData: imageDraftData
            )
            withAnimation { isEditing = false }
        }
    }

    private func handleLogout() {
        bookingFlow.logout()
    }
}

#Preview {
    NavigationStack {
        AdminProfileView()
            .environmentObject(BookingFlowState())
    }
    .preferredColorScheme(.dark)
}
