import SwiftUI
import UIKit

// MARK: - Нижний таббар (4 вкладки)

enum MainTab: Int {
    case main
    case services
    case records
    case profile
}

struct MainTabView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch bookingFlow.selectedTab {
                case .main:
                    HomeView()
                case .services:
                    ServicesView()
                case .records:
                    RecordsView()
                case .profile:
                    ProfileView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            CustomTabBar(selectedTab: $bookingFlow.selectedTab)
        }
        .ignoresSafeArea(edges: .bottom)
    }
}

// MARK: - Кастомный нижний TabBar

struct CustomTabBar: View {
    @Binding var selectedTab: MainTab

    var body: some View {
        HStack(spacing: 0) {
            tabButton(tab: .main,     title: "Главная",  iconName: "tab_home")
            tabButton(tab: .services, title: "Услуги",   iconName: "tab_services")
            tabButton(tab: .records,  title: "Записи",   iconName: "tab_records")
            tabButton(tab: .profile,  title: "Профиль",  iconName: "tab_profile")
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 21)
        .background(Color("B1"))
    }

    private func tabButton(tab: MainTab, title: String, iconName: String) -> some View {
        let isSelected = (tab == selectedTab)
        let color = isSelected ? Color("W2") : Color("G3")

        return Button {
            selectedTab = tab
        } label: {
            VStack(spacing: 8) {
                Image(iconName)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 28)
                    .foregroundColor(color)

                Text(title)
                    .typography(AppFont.text)
                    .foregroundColor(color)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Верхние табы на Главной

enum HomeTopTab: String, CaseIterable {
    case works   = "Работы"
    case reviews = "Отзывы"
    case promos  = "Акции"
}

// MARK: - Post model (server-driven)

enum PostSource: String, Codable {
    case admin
    case user
}

struct Post: Identifiable, Codable, Equatable {
    let id: UUID
    let source: PostSource
    let authorName: String
    let authorAvatarName: String?
    let carName: String
    let dateString: String
    let images: [String]     // url или /media/...
    let text: String
    let createdAt: Date
}

// MARK: - Экран «Главная»

struct HomeView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState
    @State private var selectedTopTab: HomeTopTab = .works

    private static let reviewDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "dd MMMM yyyy"
        return f
    }()

    var body: some View {
        ZStack {
            Color("B3").ignoresSafeArea()

            VStack(spacing: 5) {

                HomeTopTabBar(selectedTab: $selectedTopTab)
                    .padding(.top, 1)
                    .padding(.horizontal, 15)

                Group {
                    switch selectedTopTab {
                    case .works:
                        PostsListView(posts: bookingFlow.sortedNewsPosts)

                    case .reviews:
                        PostsListView(posts: userReviewPosts)

                    case .promos:
                        PostsListView(posts: bookingFlow.sortedPromoPosts)
                    }
                }

                Spacer(minLength: 0)
            }
        }
        .onAppear {
            Task { await bookingFlow.refreshFromServer() }
        }
    }

    private var userReviewPosts: [Post] {
        bookingFlow.approvedReviews.map { review in
            let fullName = [bookingFlow.firstName, bookingFlow.lastName]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")

            let author = fullName.isEmpty ? "Клиент VBunker31" : fullName

            let carTitle: String
            if let brand = review.carBrand, let model = review.carModel,
               !brand.isEmpty, !model.isEmpty {
                carTitle = "\(brand) \(model)"
            } else {
                carTitle = "Авто клиента"
            }

            let dateStr = HomeView.reviewDateFormatter.string(from: review.createdAt)
            let images: [String] = review.imageURL.map { [$0] } ?? []

            return Post(
                id: review.id,
                source: .user,
                authorName: author,
                authorAvatarName: nil,
                carName: carTitle,
                dateString: dateStr,
                images: images,
                text: review.text,
                createdAt: review.createdAt
            )
        }
        .sorted { $0.createdAt > $1.createdAt }
    }
}

// MARK: - Верхний таббар

struct HomeTopTabBar: View {
    @Binding var selectedTab: HomeTopTab

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 100)
                .fill(Color("B3"))
                .frame(height: 41)

            HStack(spacing: 0) {
                ForEach(HomeTopTab.allCases, id: \.self) { tab in
                    let isSelected = (tab == selectedTab)
                    let textColor = isSelected ? Color("B4") : Color("W2")

                    Button {
                        selectedTab = tab
                    } label: {
                        Text(tab.rawValue)
                            .typography(AppFont.roll1)
                            .foregroundColor(textColor)
                            .frame(maxWidth: .infinity)
                            .frame(height: 33)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Color("W2") : Color.clear)
                            )
                    }
                }
            }
            .padding(4)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Лента постов

struct PostsListView: View {
    let posts: [Post]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Color("G4").opacity(0.12))
                    .frame(height: 2)

                ForEach(posts.indices, id: \.self) { index in
                    let post = posts[index]

                    PostCardView(post: post)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if index < posts.count - 1 {
                        Rectangle()
                            .fill(Color("G4").opacity(0.12))
                            .frame(height: 2)
                    }
                }
            }
            .padding(.bottom, 16)
        }
    }
}

// MARK: - Карточка поста

struct PostCardView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState
    let post: Post

    private let headerColor = Color("B3")
    private let bodyColor   = Color("B3")

    var body: some View {
        VStack(spacing: 0) {

            ZStack(alignment: .topTrailing) {
                HStack(alignment: .center, spacing: 12) {
                    if post.source == .admin {
                        if let data = bookingFlow.avatarImageData,
                           let uiImage = UIImage(data: data) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 40, height: 40)
                                .clipShape(Circle())
                        } else {
                            Circle()
                                .fill(Color("G3"))
                                .frame(width: 40, height: 40)
                                .overlay(
                                    Text(String(companyDisplayName.first ?? "V"))
                                        .typography(AppFont.roll1)
                                        .foregroundColor(Color("BackgroundPrimary"))
                                )
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(companyDisplayName)
                                .typography(AppFont.roll1)
                                .foregroundColor(Color("W2"))

                            Text("Авто: \(post.carName)")
                                .typography(AppFont.subtitle)
                                .foregroundColor(Color("W2"))
                        }
                    } else {
                        Circle()
                            .fill(Color("G3"))
                            .frame(width: 40, height: 40)
                            .overlay(
                                Text(String(post.authorName.prefix(1)))
                                    .typography(AppFont.roll1)
                                    .foregroundColor(Color("BackgroundPrimary"))
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(post.authorName)
                                .typography(AppFont.roll1)
                                .foregroundColor(Color("W2"))

                            Text("Авто: \(post.carName)")
                                .typography(AppFont.subtitle)
                                .foregroundColor(Color("W2"))
                        }
                    }

                    Spacer()
                }

                if post.source == .admin, isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color("W2"))
                        .padding(.top, 6)
                        .padding(.trailing, 6)
                }
            }
            .padding(12)
            .background(headerColor)

            Rectangle()
                .fill(Color("G3").opacity(0.25))
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 12) {
                PostImagesBlock(post: post)

                VStack(alignment: .leading, spacing: 8) {
                    Text(post.text)
                        .typography(AppFont.text)
                        .foregroundColor(Color("W2"))
                        .fixedSize(horizontal: false, vertical: true)

                    HStack {
                        Spacer()
                        Text(post.dateString)
                            .typography(AppFont.icon)
                            .foregroundColor(Color("G3"))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
            }
            .background(bodyColor)
        }
    }

    private var companyDisplayName: String {
        let trimmed = bookingFlow.companyName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "VBunker31" : trimmed
    }

    private var isPinned: Bool {
        bookingFlow.pinnedNewsPostIDs.contains(post.id) || bookingFlow.pinnedPromoPostIDs.contains(post.id)
    }
}

// MARK: - Images block

private struct PostImagesBlock: View {
    let post: Post

    var body: some View {
        if post.images.isEmpty {
            EmptyView()
        } else if post.images.count == 1, let first = post.images.first {
            PostRemoteImage(pathOrAsset: first)
                .frame(maxWidth: .infinity)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .clipped()
        } else {
            TabView {
                ForEach(post.images, id: \.self) { path in
                    PostRemoteImage(pathOrAsset: path)
                        .frame(maxWidth: .infinity)
                        .aspectRatio(4.0 / 3.0, contentMode: .fit)
                        .clipped()
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(4.0 / 3.0, contentMode: .fit)
            .tabViewStyle(PageTabViewStyle())
        }
    }
}

private struct PostRemoteImage: View {
    let pathOrAsset: String

    var body: some View {
        if let url = APIClient.shared.absoluteURL(from: pathOrAsset) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .empty:
                    ZStack {
                        Rectangle().opacity(0.2)
                        ProgressView().tint(Color("W2"))
                    }
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure:
                    Rectangle().opacity(0.2)
                @unknown default:
                    Rectangle().opacity(0.2)
                }
            }
        } else {
            Image(pathOrAsset).resizable().scaledToFill()
        }
    }
}
