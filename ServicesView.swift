import SwiftUI

// MARK: - Модели услуг (единые для всего приложения)

struct ServiceCategory: Identifiable {
    let id: UUID
    let title: String
    let services: [ServiceItem]

    init(id: UUID = UUID(), title: String, services: [ServiceItem]) {
        self.id = id
        self.title = title
        self.services = services
    }
}

struct ServiceItem: Identifiable {
    let id: UUID
    let title: String
    let area: String
    let durationMinutes: Int
    let priceText: String
    let imageData: Data?
    var imageURL: String?

    init(
        id: UUID = UUID(),
        title: String,
        area: String,
        durationMinutes: Int,
        priceText: String,
        imageData: Data? = nil,
        imageURL: String? = nil
    ) {
        self.id = id
        self.title = title
        self.area = area
        self.durationMinutes = durationMinutes
        self.priceText = priceText
        self.imageData = imageData
        self.imageURL = imageURL
    }
}

// MARK: - Экран «Услуги»

struct ServicesView: View {

    @EnvironmentObject var bookingFlow: BookingFlowState

    let onServicePicked: (() -> Void)?

    init(onServicePicked: (() -> Void)? = nil) {
        self.onServicePicked = onServicePicked
    }

    @State private var expandedCategoryId: UUID? = nil
    @State private var selectedServiceId: UUID? = nil

    @State private var showMasterSelection: Bool = false

    private var categories: [ServiceCategory] {
        bookingFlow.servicesCatalog
    }

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Наши услуги")
                        .typography(AppFont.lead1)
                        .foregroundColor(Color("W2"))

                    Text("Конечная стоимость услуг зависит от вашего автомобиля и будет указана при подтверждении записи с администратором после звонка.")
                        .typography(AppFont.text)
                        .foregroundColor(Color("G3"))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 21)
                .padding(.top, 24)
                .padding(.bottom, 16)

                ScrollView {
                    VStack(spacing: 0) {
                        if categories.isEmpty {
                            Text("Каталог услуг пуст. Обратитесь к администратору.")
                                .typography(AppFont.text)
                                .foregroundColor(Color("G3"))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 21)
                                .padding(.top, 16)
                                .padding(.bottom, 24)
                        } else {
                            ForEach(categories) { category in
                                ServiceCategoryBlock(
                                    category: category,
                                    isExpanded: expandedCategoryId == category.id,
                                    expandedCategoryId: $expandedCategoryId,
                                    selectedServiceId: $selectedServiceId,
                                    onNextService: { service in
                                        bookingFlow.selectedService = service
                                        bookingFlow.resetMaster()

                                        if let onServicePicked {
                                            onServicePicked()
                                        } else {
                                            showMasterSelection = true
                                        }
                                    }
                                )
                            }
                        }
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showMasterSelection) {
            NavigationStack {
                MasterSelectionView()
                    .environmentObject(bookingFlow)
            }
        }
    }
}

// MARK: - Категория (исправленная)

struct ServiceCategoryBlock: View {
    let category: ServiceCategory
    let isExpanded: Bool

    @Binding var expandedCategoryId: UUID?
    @Binding var selectedServiceId: UUID?

    let onNextService: (ServiceItem) -> Void

    private var categoryBackground: Color {
        isExpanded ? Color("B1") : Color("B5")
    }

    var body: some View {
        VStack(spacing: 0) {

            // ШАПКА: один обработчик тапа, высокий приоритет, чтобы не "прокликивало" в услуги
            header
                .zIndex(10)

            Rectangle()
                .fill(Color("G4").opacity(0.5))
                .frame(height: 1)

            if isExpanded {
                VStack(spacing: 0) {
                    ForEach(category.services) { service in
                        ServiceRow(
                            service: service,
                            isSelected: selectedServiceId == service.id,
                            onTap: {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    selectedServiceId = (selectedServiceId == service.id) ? nil : service.id
                                }
                            },
                            onNext: { onNextService(service) }
                        )

                        if service.id != category.services.last?.id {
                            Rectangle().fill(Color("BackgroundPrimary")).frame(height: 4)
                        }
                    }
                }
                // ВАЖНО: при сворачивании отключаем хиты по списку услуг
                .allowsHitTesting(isExpanded)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(categoryBackground)
    }

    private var header: some View {
        HStack {
            Text(category.title)
                .typography(AppFont.lead3)
                .foregroundColor(Color("W2"))

            Spacer()

            Image(systemName: "chevron.down")
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                .foregroundColor(Color("W2"))
                .padding(.vertical, 8)
                .padding(.horizontal, 10) // увеличенная зона по стрелке
        }
        .padding(.horizontal, 21)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(Color("B3")) // непрозрачно, чтобы не было tap-through
        .contentShape(Rectangle())
        .highPriorityGesture(
            TapGesture().onEnded {
                toggleCategory()
            }
        )
    }

    private func toggleCategory() {
        withAnimation(.easeInOut(duration: 0.2)) {
            if expandedCategoryId == category.id {
                expandedCategoryId = nil
                selectedServiceId = nil
            } else {
                // Аккордеон: переключаем на новую категорию сразу
                expandedCategoryId = category.id
                selectedServiceId = nil
            }
        }
    }
}

// MARK: - Одна услуга

struct ServiceRow: View {
    let service: ServiceItem
    let isSelected: Bool
    let onTap: () -> Void
    let onNext: () -> Void

    private var rowBackground: Color { isSelected ? Color("G4") : Color("B1") }

    private var durationText: String {
        let m = service.durationMinutes
        if m == 0 { return "весь день" }
        if m % 60 == 0 {
            let h = m / 60
            return h == 1 ? "1 час" : "\(h) часа"
        }
        return "\(m) минут"
    }

    var body: some View {
        VStack(spacing: 8) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 12) {

                    Group {
                        if let data = service.imageData,
                           let uiImage = UIImage(data: data) {

                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()

                        } else if let urlString = service.imageURL,
                                  let url = APIClient.shared.absoluteURL(from: urlString) {

                            AsyncImage(url: url) { phase in
                                switch phase {
                                case .success(let image):
                                    image.resizable().scaledToFill()
                                default:
                                    RoundedRectangle(cornerRadius: 24)
                                        .fill(Color("W2"))
                                }
                            }

                        } else {
                            RoundedRectangle(cornerRadius: 24)
                                .fill(Color("W2"))
                        }
                    }
                    .frame(height: 130)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    HStack(spacing: 12) {
                        Text(service.area)
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("W2"))

                        Spacer()

                        Text(durationText)
                            .typography(AppFont.icon)
                            .foregroundColor(Color("W2"))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color("G5")))

                        Text(service.priceText)
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("W2"))
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            if isSelected {
                Button(action: onNext) {
                    Text("Далее")
                        .typography(AppFont.roll1)
                        .foregroundColor(Color("B4"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color("W2"))
                        )
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(rowBackground)
    }
}
