import Foundation
import SwiftUI
import PhotosUI
import UIKit

// MARK: - Вкладки админ-экрана

enum AdminServicesTab: String, CaseIterable {
    case services = "Услуги"
    case masters  = "Мастера"
}

// MARK: - Основной экран «Услуги» для админа

struct AdminServicesView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState
    @State private var selectedTab: AdminServicesTab = .services

    // Редактирование услуги
    @State private var editingService: ServiceItem? = nil

    // Создание услуги
    @State private var showCreateService = false

    // Редактирование мастера
    @State private var editingMaster: AdminMaster?

    var body: some View {
        ZStack {
            Color("BackgroundPrimary")
                .ignoresSafeArea()

            VStack(spacing: 16) {

                Text("Наши услуги")
                    .typography(AppFont.lead1)
                    .foregroundColor(Color("W2"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 24)
                    .padding(.horizontal, 21)

                AdminServicesTopTabBar(selectedTab: $selectedTab)
                    .padding(.horizontal, 21)

                Group {
                    switch selectedTab {
                    case .services:
                        servicesTab
                    case .masters:
                        mastersTab
                    }
                }

                Spacer(minLength: 0)
            }
        }
        // Редактирование существующей услуги
        .sheet(item: $editingService) { service in
            let currentCategory = categoryTitle(for: service)
                ?? bookingFlow.allServiceCategories.first
                ?? "Категория"

            AdminServiceEditorViewUnified(
                allCategories: defaultCategoryList(),
                initialCategory: currentCategory,
                initialService: service,
                onSave: { updatedCategory, updated in
                    bookingFlow.updateService(
                        serviceId: updated.id,
                        newCategory: updatedCategory,
                        newTitle: updated.title, // сохраняем title как есть
                        newArea: updated.area,
                        newDurationMinutes: updated.durationMinutes,
                        newPriceRubles: parsePrice(updated.priceText),
                        newImageData: updated.imageData
                    )
                },
                onDelete: {
                    bookingFlow.deleteService(serviceId: service.id)
                }
            )
        }
        // Создание новой услуги
        .sheet(isPresented: $showCreateService) {
            AdminServiceEditorViewUnified(
                allCategories: defaultCategoryList(),
                initialCategory: bookingFlow.allServiceCategories.first ?? "Тонировка",
                initialService: nil,
                onSave: { category, newService in
                    bookingFlow.addService(
                        categoryTitle: category,
                        title: category, // используем категорию как title
                        area: newService.area,
                        durationMinutes: newService.durationMinutes,
                        priceRubles: parsePrice(newService.priceText),
                        imageData: newService.imageData
                    )
                },
                onDelete: nil
            )
        }
        // Редактирование/создание мастера
        .sheet(item: $editingMaster) { master in
            let isCreating = master.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

            AdminMasterEditorView(
                allCategories: defaultCategoryList(),
                initialMaster: isCreating ? nil : master
            ) { updated in
                if isCreating {
                    bookingFlow.addMaster(
                        name: updated.name,
                        categories: updated.categories,
                        imageData: updated.imageData
                    )
                } else {
                    bookingFlow.updateMaster(updated: updated)
                }
            }
        }
    }

    /// Текущий список доступных категорий: 5 базовых + добавленные
    private func defaultCategoryList() -> [String] {
        let base = ["Тонировка", "Бронирование", "Полировка", "Акции", "Доп. услуги"]
        let fromState = bookingFlow.allServiceCategories
        return Array(Set(base).union(fromState)).sorted()
    }

    /// Найти заголовок категории, в которой лежит услуга
    private func categoryTitle(for service: ServiceItem) -> String? {
        for cat in bookingFlow.servicesCatalog {
            if cat.services.contains(where: { $0.id == service.id }) {
                return cat.title
            }
        }
        return nil
    }

    // MARK: - Вкладка «Услуги»

    private var servicesTab: some View {
        VStack(spacing: 16) {

            Button {
                showCreateService = true
            } label: {
                HStack {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 18, weight: .medium))
                    Text("Добавить услугу")
                        .typography(AppFont.roll1)
                }
                .foregroundColor(Color("B4"))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color("W2")))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 21)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 8) {
                    ForEach(bookingFlow.servicesCatalog) { category in
                        AdminServiceCategorySectionUnified(
                            category: category,
                            onEdit: { service in
                                editingService = service
                            }
                        )
                    }
                }
                .padding(.bottom, 24)
            }
        }
    }

    // MARK: - Вкладка «Мастера»

    private var mastersTab: some View {
        VStack(spacing: 16) {

            Button {
                editingMaster = AdminMaster(name: "", categories: [])
            } label: {
                HStack {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 18, weight: .medium))
                    Text("Добавить мастера")
                        .typography(AppFont.roll1)
                }
                .foregroundColor(Color("B4"))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color("W2")))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 21)

            if bookingFlow.adminMasters.isEmpty {
                Text("Мастеров пока нет. Добавьте первого.")
                    .typography(AppFont.text)
                    .foregroundColor(Color("G3"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 21)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        ForEach(bookingFlow.adminMasters) { master in
                            AdminMasterRow(
                                master: master,
                                onEdit: { editingMaster = master }
                            )
                        }
                    }
                    .padding(.horizontal, 21)
                    .padding(.bottom, 24)
                }
            }
        }
    }
}

// MARK: - Верхний таббар «Услуги / Мастера»

struct AdminServicesTopTabBar: View {
    @Binding var selectedTab: AdminServicesTab

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 100)
                .fill(Color("B3"))
                .frame(height: 41)

            HStack(spacing: 0) {
                ForEach(AdminServicesTab.allCases, id: \.self) { tab in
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

// MARK: - Секция категории услуг

struct AdminServiceCategorySectionUnified: View {
    let category: ServiceCategory
    let onEdit: (ServiceItem) -> Void

    @State private var isExpanded: Bool = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(category.title)
                    .typography(AppFont.lead2)
                    .foregroundColor(Color("W2"))

                Spacer()

                Button {
                    withAnimation { isExpanded.toggle() }
                } label: {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color("W2"))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color("B3"))

            if isExpanded {
                ForEach(category.services) { service in
                    AdminServiceRowUnified(
                        service: service,
                        onEdit: { onEdit(service) }
                    )
                    .background(Color("B3"))
                }
            }
        }
    }
}

// MARK: - Одна услуга в списке

struct AdminServiceRowUnified: View {
    let service: ServiceItem
    let onEdit: () -> Void

    private var durationText: String {
        let m = service.durationMinutes
        if m == 0 { return "целый день" }
        if m >= 60, m % 60 == 0 {
            let h = m / 60
            return h == 1 ? "1 час" : "\(h) часа"
        }
        if m >= 60 {
            let h = m / 60
            let mins = m % 60
            return "\(h) ч \(mins) мин"
        }
        return "\(m) минут"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {

            HStack(alignment: .top, spacing: 12) {

                ZStack {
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
                .frame(height: 120)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 24))

                Button { onEdit() } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "pencil")
                            .font(.system(size: 18, weight: .medium))
                        Text("Изменить")
                            .typography(AppFont.icon)
                    }
                    .foregroundColor(Color("W2"))
                    .frame(width: 90, height: 90)
                    .background(RoundedRectangle(cornerRadius: 24).fill(Color("G3")))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            VStack(alignment: .leading, spacing: 6) {
                Text(service.area)
                    .typography(AppFont.lead3)
                    .foregroundColor(Color("W2"))

                HStack(spacing: 10) {
                    Text(durationText)
                        .typography(AppFont.icon)
                        .foregroundColor(Color("W2"))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color("G3")))

                    Spacer()

                    Text(service.priceText)
                        .typography(AppFont.lead3)
                        .foregroundColor(Color("W2"))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }
}

// MARK: - Редактор услуги (как у тебя, без изменений логики)

struct AdminServiceEditorViewUnified: View {
    @Environment(\.dismiss) private var dismiss

    let allCategories: [String]
    let initialCategory: String
    let initialService: ServiceItem?
    let onSave: (String, ServiceItem) -> Void
    let onDelete: (() -> Void)?

    @State private var category: String
    @State private var useCustomCategory: Bool = false

    @State private var area: String
    @State private var priceRubles: String
    @State private var selectedDuration: Int?

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var imageData: Data?

    @State private var showDeleteAlert: Bool = false

    private let durationOptions: [Int] = {
        var values: [Int] = [0]
        for m in stride(from: 30, through: 360, by: 30) { values.append(m) }
        return values
    }()

    init(
        allCategories: [String],
        initialCategory: String,
        initialService: ServiceItem?,
        onSave: @escaping (String, ServiceItem) -> Void,
        onDelete: (() -> Void)?
    ) {
        self.allCategories = allCategories
        self.initialCategory = initialCategory
        self.initialService = initialService
        self.onSave = onSave
        self.onDelete = onDelete

        _category = State(initialValue: initialCategory)
        _area = State(initialValue: initialService?.area ?? "")
        _selectedDuration = State(initialValue: initialService?.durationMinutes ?? 60)
        _priceRubles = State(initialValue: AdminServiceEditorViewUnified.parsePriceTextToDigits(initialService?.priceText) ?? "")
        _imageData = State(initialValue: initialService?.imageData)
    }

    private var canSave: Bool {
        !category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !area.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (Int(priceRubles) ?? 0) >= 0 &&
        (selectedDuration ?? 0) >= 0
    }

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            VStack(spacing: 20) {
                HStack(spacing: 12) {
                    Button { dismiss() } label: {
                        Image("icon_back").renderingMode(.template).foregroundColor(Color("W2"))
                    }

                    Text(initialService == nil ? "Новая услуга" : "Редактор услуги")
                        .typography(AppFont.lead1)
                        .foregroundColor(Color("W2"))

                    Spacer()
                }
                .padding(.horizontal, 21)
                .padding(.top, 24)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Категория").typography(AppFont.text).foregroundColor(Color("G3"))

                            if !allCategories.isEmpty {
                                Menu {
                                    ForEach(allCategories, id: \.self) { cat in
                                        Button(cat) {
                                            category = cat
                                            useCustomCategory = false
                                        }
                                    }
                                    Button("Новая категория") {
                                        category = ""
                                        useCustomCategory = true
                                    }
                                } label: {
                                    HStack {
                                        Text(category.isEmpty ? "Выберите категорию" : category)
                                            .typography(AppFont.roll1)
                                            .foregroundColor(category.isEmpty ? Color("G3") : Color("B4"))

                                        Spacer()

                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(Color("G3"))
                                    }
                                    .padding(.horizontal, 14)
                                    .frame(height: 48)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color("W2")))
                                }
                            }

                            if useCustomCategory || allCategories.isEmpty {
                                TextField("Введите новую категорию", text: $category)
                                    .font(AppFont.roll1.font)
                                    .foregroundColor(Color("B4"))
                                    .padding(.horizontal, 14)
                                    .frame(height: 48)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color("W2")))
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Область/Зона").typography(AppFont.text).foregroundColor(Color("G3"))

                            TextField("Например: Передние стекла", text: $area)
                                .font(AppFont.roll1.font)
                                .foregroundColor(Color("B4"))
                                .padding(.horizontal, 14)
                                .frame(height: 48)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color("W2")))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Фото").typography(AppFont.text).foregroundColor(Color("G3"))

                            PhotosPicker(selection: $selectedPhoto, matching: .images, photoLibrary: .shared()) {
                                HStack {
                                    Image(systemName: "photo.on.rectangle").font(.system(size: 18, weight: .medium))
                                    Text(imageData == nil ? "Добавить фото" : "Изменить фото")
                                        .typography(AppFont.roll1)
                                }
                                .foregroundColor(Color("B4"))
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(RoundedRectangle(cornerRadius: 14).fill(Color("W2")))
                            }

                            Group {
                                if let data = imageData, let uiImage = UIImage(data: data) {
                                    Image(uiImage: uiImage)
                                        .resizable()
                                        .scaledToFill()

                                } else if let urlString = initialService?.imageURL,
                                          let url = APIClient.shared.absoluteURL(from: urlString) {

                                    AsyncImage(url: url) { phase in
                                        switch phase {
                                        case .success(let image):
                                            image.resizable().scaledToFill()
                                        default:
                                            Color("W2")
                                        }
                                    }

                                } else {
                                    Color("W2")
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 180)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Время на услугу").typography(AppFont.text).foregroundColor(Color("G3"))

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(durationOptions, id: \.self) { value in
                                        let isSelected = selectedDuration == value
                                        let label: String = {
                                            if value == 0 { return "Целый день" }
                                            if value >= 60, value % 60 == 0 {
                                                let h = value / 60
                                                return h == 1 ? "1 час" : "\(h) часа"
                                            }
                                            if value >= 60 {
                                                let h = value / 60
                                                let mins = value % 60
                                                return "\(h) ч \(mins) мин"
                                            }
                                            return "\(value) минут"
                                        }()

                                        Text(label)
                                            .typography(AppFont.icon)
                                            .foregroundColor(isSelected ? Color("B4") : Color("W2"))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(
                                                RoundedRectangle(cornerRadius: 10)
                                                    .fill(isSelected ? Color("W2") : Color("B1"))
                                            )
                                            .onTapGesture { selectedDuration = value }
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Цена (только цифры)").typography(AppFont.text).foregroundColor(Color("G3"))

                            TextField("Например: 4400", text: $priceRubles)
                                .keyboardType(.numberPad)
                                .font(AppFont.roll1.font)
                                .foregroundColor(Color("B4"))
                                .padding(.horizontal, 14)
                                .frame(height: 48)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color("W2")))
                        }
                    }
                    .padding(.horizontal, 21)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }

                if onDelete != nil, initialService != nil {
                    Button {
                        showDeleteAlert = true
                    } label: {
                        Text("Удалить услугу")
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("W2"))
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color("B3")))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 21)
                    .padding(.bottom, 16)
                    .alert("Удалить услугу?", isPresented: $showDeleteAlert) {
                        Button("Отмена", role: .cancel) {}
                        Button("Удалить", role: .destructive) {
                            onDelete?()
                            dismiss()
                        }
                    } message: {
                        Text("Вы действительно хотите удалить эту услугу?")
                    }
                }

                Button {
                    let minutes = selectedDuration ?? 60
                    let priceInt = Int(priceRubles) ?? 0

                    let titleToUse = initialService?.title ?? category

                    let service = ServiceItem(
                        id: initialService?.id ?? UUID(),
                        title: titleToUse,
                        area: area.trimmingCharacters(in: .whitespacesAndNewlines),
                        durationMinutes: minutes,
                        priceText: "от \(priceInt) ₽",
                        imageData: imageData,
                        imageURL: initialService?.imageURL   // ← ВАЖНО: сохраняем старый url
                    )

                    onSave(category.trimmingCharacters(in: .whitespacesAndNewlines), service)
                    dismiss()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(canSave ? Color("W2") : Color("G4"))
                        Text("Сохранить")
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
        .onChange(of: selectedPhoto) { _, newItem in
            guard let item = newItem else { imageData = nil; return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    await MainActor.run { imageData = data }
                }
            }
        }
    }

    private static func parsePriceTextToDigits(_ text: String?) -> String? {
        guard let text else { return nil }
        let digits = text.filter { $0.isNumber }
        return digits.isEmpty ? nil : digits
    }
}

// MARK: - Строка мастера

struct AdminMasterRow: View {
    let master: AdminMaster
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            let avatarSize: CGFloat = 48

            Group {
                if let data = master.imageData, let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else if let urlString = master.imageURL,
                          let url = APIClient.shared.absoluteURL(from: urlString) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        default:
                            Color("G3")
                        }
                    }
                } else {
                    Color("G3")
                }
            }
            .frame(width: avatarSize, height: avatarSize)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(master.name)
                    .typography(AppFont.roll1)
                    .foregroundColor(Color("W2"))

                if !master.categories.isEmpty {
                    Text(master.categories.sorted().joined(separator: " • "))
                        .typography(AppFont.subtitle)
                        .foregroundColor(Color("G3"))
                }
            }

            Spacer()

            Button { onEdit() } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 16, weight: .medium))
            }
            .foregroundColor(Color("W2"))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color("B1")))
    }
}

// MARK: - Редактор мастера

struct AdminMasterEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var bookingFlow: BookingFlowState

    let allCategories: [String]
    let initialMaster: AdminMaster?
    let onSave: (AdminMaster) -> Void

    @State private var name: String = ""
    @State private var selectedCategories: Set<String> = []
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var imageData: Data?

    @State private var showDeleteAlert: Bool = false

    init(
        allCategories: [String],
        initialMaster: AdminMaster?,
        onSave: @escaping (AdminMaster) -> Void
    ) {
        self.allCategories = allCategories
        self.initialMaster = initialMaster
        self.onSave = onSave

        _name = State(initialValue: initialMaster?.name ?? "")
        _selectedCategories = State(initialValue: initialMaster?.categories ?? [])
        _imageData = State(initialValue: initialMaster?.imageData)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            VStack(spacing: 20) {
                HStack(spacing: 12) {
                    Button { dismiss() } label: {
                        Image("icon_back").renderingMode(.template).foregroundColor(Color("W2"))
                    }

                    Text(initialMaster == nil ? "Новый мастер" : "Редактор мастера")
                        .typography(AppFont.lead1)
                        .foregroundColor(Color("W2"))

                    Spacer()
                }
                .padding(.horizontal, 21)
                .padding(.top, 24)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Имя мастера")
                                .typography(AppFont.text)
                                .foregroundColor(Color("G3"))

                            TextField("Например: Антон", text: $name)
                                .font(AppFont.roll1.font)
                                .foregroundColor(Color("B4"))
                                .padding(.horizontal, 14)
                                .frame(height: 48)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color("W2")))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Категории услуг")
                                .typography(AppFont.text)
                                .foregroundColor(Color("G3"))

                            if allCategories.isEmpty {
                                Text("Пока нет категорий. Добавьте хотя бы одну услугу.")
                                    .typography(AppFont.subtitle)
                                    .foregroundColor(Color("G3"))
                            } else {
                                LazyVGrid(
                                    columns: [GridItem(.adaptive(minimum: 90), spacing: 8)],
                                    spacing: 8
                                ) {
                                    ForEach(allCategories, id: \.self) { cat in
                                        let isSelected = selectedCategories.contains(cat)
                                        Text(cat)
                                            .typography(AppFont.icon)
                                            .foregroundColor(isSelected ? Color("B4") : Color("W2"))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(
                                                RoundedRectangle(cornerRadius: 10)
                                                    .fill(isSelected ? Color("W2") : Color("B1"))
                                            )
                                            .onTapGesture {
                                                if isSelected { selectedCategories.remove(cat) }
                                                else { selectedCategories.insert(cat) }
                                            }
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Фото")
                                .typography(AppFont.text)
                                .foregroundColor(Color("G3"))

                            PhotosPicker(selection: $selectedPhoto, matching: .images, photoLibrary: .shared()) {
                                HStack {
                                    Image(systemName: "person.crop.circle.badge.plus")
                                        .font(.system(size: 18, weight: .medium))
                                    Text(imageData == nil ? "Добавить фото" : "Изменить фото")
                                        .typography(AppFont.roll1)
                                }
                                .foregroundColor(Color("B4"))
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(RoundedRectangle(cornerRadius: 14).fill(Color("W2")))
                            }

                            if let data = imageData, let uiImage = UIImage(data: data) {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 120, height: 120)
                                    .clipShape(Circle())
                            } else if let urlString = initialMaster?.imageURL,
                                      let url = APIClient.shared.absoluteURL(from: urlString) {
                                AsyncImage(url: url) { phase in
                                    switch phase {
                                    case .success(let image):
                                        image.resizable().scaledToFill()
                                    default:
                                        Circle().fill(Color("G3"))
                                    }
                                }
                                .frame(width: 120, height: 120)
                                .clipShape(Circle())
                            }
                        }
                    }
                    .padding(.horizontal, 21)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }

                if let existing = initialMaster {
                    Button(role: .destructive) {
                        showDeleteAlert = true
                    } label: {
                        Text("Удалить мастера")
                            .typography(AppFont.roll1)
                            .foregroundColor(Color("W2"))
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color("B3")))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 21)
                    .padding(.bottom, 8)
                    .alert("Удалить мастера?", isPresented: $showDeleteAlert) {
                        Button("Отмена", role: .cancel) {}
                        Button("Удалить", role: .destructive) {
                            bookingFlow.deleteMaster(id: existing.id)
                            dismiss()
                        }
                    } message: {
                        Text("Вы действительно хотите удалить этого мастера? Это действие нельзя отменить.")
                    }
                }

                Button {
                    let master = AdminMaster(
                        id: initialMaster?.id ?? UUID(),
                        name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                        categories: selectedCategories,
                        imageData: imageData,
                        imageURL: initialMaster?.imageURL    // ← ВАЖНО
                    )
                    onSave(master)
                    dismiss()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(canSave ? Color("W2") : Color("G4"))
                        Text("Сохранить")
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
        .onChange(of: selectedPhoto) { _, newItem in
            guard let item = newItem else { imageData = nil; return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    await MainActor.run { imageData = data }
                }
            }
        }
    }
}

// MARK: - Вспомогательные функции

func parsePrice(_ priceText: String) -> Int {
    let digits = priceText.filter { $0.isNumber }
    return Int(digits) ?? 0
}
