import SwiftUI
import PhotosUI

struct ReviewFormView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState
    @Environment(\.dismiss) private var dismiss

    let booking: Booking

    @State private var text: String = ""
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var imageData: Data?

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    Text("Отзыв")
                        .typography(AppFont.lead1)
                        .foregroundColor(Color("W2"))
                    Spacer()
                }
                .padding(.horizontal, 21)
                .padding(.top, 24)

                TextEditor(text: $text)
                    .font(AppFont.text.font)
                    .foregroundColor(Color("W2"))
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color("B1")))
                    .padding(.horizontal, 21)

                PhotosPicker(selection: $selectedPhoto, matching: .images, photoLibrary: .shared()) {
                    Text(imageData == nil ? "Добавить фото" : "Фото выбрано")
                        .typography(AppFont.roll1)
                        .foregroundColor(Color("B4"))
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color("W2")))
                        .padding(.horizontal, 21)
                }

                Button {
                    bookingFlow.addReview(for: booking, text: text, imageData: imageData)
                    dismiss()
                } label: {
                    Text("Отправить")
                        .typography(AppFont.lead2)
                        .foregroundColor(Color("B4"))
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color("W2")))
                        .padding(.horizontal, 21)
                }

                Spacer(minLength: 0)
            }
        }
        .onChange(of: selectedPhoto) { _, newValue in
            guard let item = newValue else {
                imageData = nil
                return
            }

            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    await MainActor.run { imageData = data }
                }
            }
        }
    }
}
