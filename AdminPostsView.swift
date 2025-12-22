import SwiftUI
import UIKit
import PhotosUI

enum AdminPostsTab: String, CaseIterable {
    case news    = "Новости"
    case reviews = "Отзывы"
    case promos  = "Акции"
}

struct AdminPostsView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState

    @State private var selectedTab: AdminPostsTab = .news
    @State private var showNewsForm: Bool = false
    @State private var showPromoForm: Bool = false
    @State private var showPendingReviews: Bool = false

    @State private var postToDelete: Post?
    @State private var pendingReviewToDelete: UserReview?
    @State private var approvedReviewToDelete: UserReview?

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            VStack(spacing: 16) {
                Text("Посты")
                    .typography(AppFont.lead1)
                    .foregroundColor(Color("W2"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 24)
                    .padding(.horizontal, 21)

                AdminPostsTopTabBar(selectedTab: $selectedTab)
                    .padding(.horizontal, 21)

                Group {
                    switch selectedTab {
                    case .news:
                        newsTab
                    case .reviews:
                        reviewsTab
                    case .promos:
                        promosTab
                    }
                }

                Spacer(minLength: 0)
            }
        }
        .onAppear {
            Task { await bookingFlow.refreshFromServer() }
        }
        .sheet(isPresented: $showNewsForm) {
            AdminPostFormView(
                title: "Новая новость",
                needsCarName: true,
                onSaveNews: { text, carName, imagesData in
                    bookingFlow.addNewsPost(text: text, carName: carName, imagesData: imagesData)
                },
                onSavePromo: nil
            )
        }
        .sheet(isPresented: $showPromoForm) {
            AdminPostFormView(
                title: "Новая акция",
                needsCarName: false,
                onSaveNews: nil,
                onSavePromo: { text, imagesData in
                    bookingFlow.addPromoPost(text: text, imagesData: imagesData)
                }
            )
        }
        .alert("Удалить пост?", isPresented: Binding(
            get: { postToDelete != nil },
            set: { if !$0 { postToDelete = nil } }
        )) {
            Button("Удалить", role: .destructive) {
                if let post = postToDelete {
                    if selectedTab == .news {
                        bookingFlow.deleteNewsPost(post)
                    } else if selectedTab == .promos {
                        bookingFlow.deletePromoPost(post)
                    }
                }
                postToDelete = nil
            }
            Button("Отмена", role: .cancel) { postToDelete = nil }
        } message: {
            Text("Это действие нельзя отменить.")
        }
        .alert("Удалить отзыв?", isPresented: Binding(
            get: { pendingReviewToDelete != nil || approvedReviewToDelete != nil },
            set: { if !$0 { pendingReviewToDelete = nil; approvedReviewToDelete = nil } }
        )) {
            Button("Удалить", role: .destructive) {
                if let review = pendingReviewToDelete {
                    bookingFlow.deleteReview(review)
                    pendingReviewToDelete = nil
                } else if let review = approvedReviewToDelete {
                    bookingFlow.deleteReview(review)
                    approvedReviewToDelete = nil
                }
            }
            Button("Отмена", role: .cancel) {
                pendingReviewToDelete = nil
                approvedReviewToDelete = nil
            }
        } message: {
            Text("Это действие нельзя отменить.")
        }
    }

    private var newsTab: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 16) {
                Button { showNewsForm = true } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 18, weight: .medium))
                        Text("Добавить новость").typography(AppFont.roll1)
                    }
                    .foregroundColor(Color("B4"))
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color("W2")))
                }
                .buttonStyle(.plain)

                if bookingFlow.sortedNewsPosts.isEmpty {
                    Text("Пока нет новостей. Добавьте первую.")
                        .typography(AppFont.text)
                        .foregroundColor(Color("G3"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 21)

            if !bookingFlow.sortedNewsPosts.isEmpty {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        ForEach(bookingFlow.sortedNewsPosts) { post in
                            ZStack(alignment: .topTrailing) {
                                PostCardView(post: post)

                                Menu {
                                    let isPinned = bookingFlow.pinnedNewsPostIDs.contains(post.id)
                                    Button(isPinned ? "Открепить" : "Закрепить") {
                                        bookingFlow.togglePinNews(post)
                                    }
                                    Button("Удалить", role: .destructive) {
                                        postToDelete = post
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(Color("W2"))
                                        .padding(8)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 21)
                    .padding(.bottom, 24)
                }
            }
        }
    }

    private var promosTab: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 16) {
                Button { showPromoForm = true } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 18, weight: .medium))
                        Text("Добавить акцию").typography(AppFont.roll1)
                    }
                    .foregroundColor(Color("B4"))
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color("W2")))
                }
                .buttonStyle(.plain)

                if bookingFlow.sortedPromoPosts.isEmpty {
                    Text("Пока нет акций. Добавьте первую.")
                        .typography(AppFont.text)
                        .foregroundColor(Color("G3"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 21)

            if !bookingFlow.sortedPromoPosts.isEmpty {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        ForEach(bookingFlow.sortedPromoPosts) { post in
                            ZStack(alignment: .topTrailing) {
                                PostCardView(post: post)

                                Menu {
                                    let isPinned = bookingFlow.pinnedPromoPostIDs.contains(post.id)
                                    Button(isPinned ? "Открепить" : "Закрепить") {
                                        bookingFlow.togglePinPromo(post)
                                    }
                                    Button("Удалить", role: .destructive) {
                                        postToDelete = post
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(Color("W2"))
                                        .padding(8)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 21)
                    .padding(.bottom, 24)
                }
            }
        }
    }

    private var reviewsTab: some View {
        VStack(spacing: 12) {
            HStack {
                Text(showPendingReviews ? "Отзывы на модерации" : "Опубликованные отзывы")
                    .typography(AppFont.roll1)
                    .foregroundColor(Color("W2"))

                Spacer()

                Button {
                    withAnimation { showPendingReviews.toggle() }
                } label: {
                    Text(showPendingReviews ? "Показать опубликованные" : "Показать на модерации")
                        .typography(AppFont.icon)
                        .foregroundColor(Color("W2"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color("B1")))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 8)
            .padding(.horizontal, 21)

            if showPendingReviews {
                pendingReviewsList
            } else {
                approvedReviewsList
            }
        }
    }

    private var pendingReviewsList: some View {
        Group {
            if bookingFlow.sortedPendingReviews.isEmpty {
                Text("Отзывов на модерации пока нет.")
                    .typography(AppFont.text)
                    .foregroundColor(Color("G3"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 21)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        ForEach(bookingFlow.sortedPendingReviews) { review in
                            ZStack(alignment: .topTrailing) {
                                AdminReviewCard(
                                    review: review,
                                    onApprove: { bookingFlow.approveReview(review) },
                                    onDelete: { pendingReviewToDelete = review }
                                )

                                Menu {
                                    let isPinned = bookingFlow.pinnedPendingReviewIDs.contains(review.id)
                                    Button(isPinned ? "Открепить" : "Закрепить") {
                                        bookingFlow.togglePinPendingReview(review)
                                    }
                                    Button("Удалить", role: .destructive) {
                                        pendingReviewToDelete = review
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(Color("W2"))
                                        .padding(8)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 21)
                    .padding(.bottom, 24)
                }
            }
        }
    }

    private var approvedReviewsList: some View {
        Group {
            if bookingFlow.sortedApprovedReviews.isEmpty {
                Text("Опубликованных отзывов пока нет.")
                    .typography(AppFont.text)
                    .foregroundColor(Color("G3"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 21)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        ForEach(bookingFlow.sortedApprovedReviews) { review in
                            ZStack(alignment: .topTrailing) {
                                AdminReviewCard(
                                    review: review,
                                    onApprove: nil,
                                    onDelete: { approvedReviewToDelete = review }
                                )

                                Menu {
                                    let isPinned = bookingFlow.pinnedApprovedReviewIDs.contains(review.id)
                                    Button(isPinned ? "Открепить" : "Закрепить") {
                                        bookingFlow.togglePinApprovedReview(review)
                                    }
                                    Button("Удалить", role: .destructive) {
                                        approvedReviewToDelete = review
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(Color("W2"))
                                        .padding(8)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 21)
                    .padding(.bottom, 24)
                }
            }
        }
    }
}

struct AdminPostsTopTabBar: View {
    @Binding var selectedTab: AdminPostsTab

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 100)
                .fill(Color("B3"))
                .frame(height: 41)

            HStack(spacing: 0) {
                ForEach(AdminPostsTab.allCases, id: \.self) { tab in
                    let isSelected = (tab == selectedTab)
                    let textColor = isSelected ? Color("B4") : Color("W2")

                    Button { selectedTab = tab } label: {
                        Text(tab.rawValue)
                            .typography(AppFont.roll1)
                            .foregroundColor(textColor)
                            .frame(maxWidth: .infinity)
                            .frame(height: 33)
                            .background(Capsule().fill(isSelected ? Color("W2") : Color.clear))
                    }
                }
            }
            .padding(4)
        }
        .frame(maxWidth: .infinity)
    }
}

struct AdminReviewCard: View {
    let review: UserReview
    let onApprove: (() -> Void)?
    let onDelete: (() -> Void)?

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "dd MMMM yyyy"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(review.text)
                .typography(AppFont.text)
                .foregroundColor(Color("W2"))
                .frame(maxWidth: .infinity, alignment: .leading)

            if let urlStr = review.imageURL,
               let url = APIClient.shared.absoluteURL(from: urlStr) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        ZStack {
                            RoundedRectangle(cornerRadius: 12).fill(Color("B1"))
                            ProgressView().tint(Color("W2"))
                        }
                        .frame(height: 180)

                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 180)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                    case .failure:
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color("B1"))
                            .frame(height: 180)

                    @unknown default:
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color("B1"))
                            .frame(height: 180)
                    }
                }
                
                .frame(maxWidth: .infinity)
                .frame(height: 180)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 4) {
                if review.carBrand != nil || review.carModel != nil {
                    Text("Авто: \((review.carBrand ?? "")) \(review.carModel ?? "")")
                        .typography(AppFont.subtitle)
                        .foregroundColor(Color("W2"))
                }

                Text(Self.dateFormatter.string(from: review.createdAt))
                    .typography(AppFont.icon)
                    .foregroundColor(Color("G3"))
            }

            if onApprove != nil || onDelete != nil {
                HStack(spacing: 12) {
                    if let onDelete {
                        Button(action: onDelete) {
                            Text("Удалить")
                                .typography(AppFont.roll1)
                                .foregroundColor(Color("W2"))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color("B1")))
                        }
                        .buttonStyle(.plain)
                    }

                    if let onApprove {
                        Button(action: onApprove) {
                            Text("Подтвердить")
                                .typography(AppFont.roll1)
                                .foregroundColor(Color("B4"))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color("W2")))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color("B1")))
    }
}

struct AdminPostFormView: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let needsCarName: Bool
    let onSaveNews: ((String, String, [Data]) -> Void)?
    let onSavePromo: ((String, [Data]) -> Void)?

    @State private var postText: String = ""
    @State private var carName: String = ""
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var imagesData: [Data] = []

    private var canSave: Bool {
        let textOK = !postText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let imagesOK = !imagesData.isEmpty
        if needsCarName {
            return textOK && imagesOK && !carName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        } else {
            return textOK && imagesOK
        }
    }

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            VStack(spacing: 20) {
                HStack(spacing: 12) {
                    Button { dismiss() } label: {
                        Image("icon_back").renderingMode(.template).foregroundColor(Color("W2"))
                    }

                    Text(title).typography(AppFont.lead1).foregroundColor(Color("W2"))
                    Spacer()
                }
                .padding(.horizontal, 21)
                .padding(.top, 24)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Текст").typography(AppFont.text).foregroundColor(Color("G3"))

                            ZStack(alignment: .topLeading) {
                                TextEditor(text: $postText)
                                    .font(AppFont.text.font)
                                    .foregroundColor(Color("W2"))
                                    .padding(10)
                                    .frame(minHeight: 160)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color("B1")))

                                if postText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Text(needsCarName ? "Опишите новость…" : "Опишите акцию…")
                                        .typography(AppFont.subtitle)
                                        .foregroundColor(Color("G3"))
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 14)
                                }
                            }
                        }

                        if needsCarName {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Авто (отобразится в шапке)")
                                    .typography(AppFont.text)
                                    .foregroundColor(Color("G3"))

                                TextField("Например: BMW M5", text: $carName)
                                    .font(AppFont.roll1.font)
                                    .foregroundColor(Color("B4"))
                                    .padding(.horizontal, 14)
                                    .frame(height: 48)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color("W2")))
                            }
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Фото").typography(AppFont.text).foregroundColor(Color("G3"))

                            PhotosPicker(
                                selection: $selectedPhotos,
                                maxSelectionCount: 10,
                                matching: .images,
                                photoLibrary: .shared()
                            ) {
                                HStack {
                                    Image(systemName: "photo.on.rectangle")
                                        .font(.system(size: 18, weight: .medium))
                                    Text(imagesData.isEmpty ? "Добавить фото" : "Изменить фото (\(imagesData.count))")
                                        .typography(AppFont.roll1)
                                }
                                .foregroundColor(Color("B4"))
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(RoundedRectangle(cornerRadius: 14).fill(Color("W2")))
                            }

                            if !imagesData.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(Array(imagesData.enumerated()), id: \.offset) { _, data in
                                            if let uiImage = UIImage(data: data) {
                                                Image(uiImage: uiImage)
                                                    .resizable()
                                                    .scaledToFill()
                                                    .frame(width: 120, height: 120)
                                                    .clipped()
                                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 21)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }

                Button {
                    if needsCarName {
                        onSaveNews?(postText, carName, imagesData)
                    } else {
                        onSavePromo?(postText, imagesData)
                    }
                    dismiss()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16).fill(canSave ? Color("W2") : Color("G4"))
                        Text("Опубликовать")
                            .typography(AppFont.lead2)
                            .foregroundColor(canSave ? Color("B4") : Color("W2"))
                    }
                    .frame(height: 60)
                    .padding(.horizontal, 21)
                    .padding(.bottom, 24)
                }
                .disabled(!canSave)
            }
        }
        .onChange(of: selectedPhotos) { _, newItems in
            Task {
                var loaded: [Data] = []
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        loaded.append(data)
                    }
                }
                await MainActor.run { imagesData = loaded }
            }
        }
    }
}
