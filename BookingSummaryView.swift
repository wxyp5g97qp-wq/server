import SwiftUI

struct BookingSummaryView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState
    @Environment(\.dismiss) private var dismiss

    let onSuccess: (() -> Void)?

    init(onSuccess: (() -> Void)? = nil) {
        self.onSuccess = onSuccess
    }

    @State private var showSuccessAlert: Bool = false
    @State private var clientPhone: String = ""

    // Только для админа: модальные показы шагов
    @State private var showAdminServices: Bool = false
    @State private var showAdminMasters: Bool = false
    @State private var showAdminTimePicker: Bool = false

    private var isAdmin: Bool { bookingFlow.userRole == .admin }

    private var isFormComplete: Bool {
        let hasService = bookingFlow.selectedServiceTitle != nil
        let hasMaster  = bookingFlow.selectedMasterName != nil
        let hasDate    = bookingFlow.selectedDate != nil
        let hasTime    = bookingFlow.selectedTime != nil

        if isAdmin {
            let phone = clientPhone.trimmingCharacters(in: .whitespacesAndNewlines)
            return hasService && hasMaster && hasDate && hasTime && !phone.isEmpty
        } else {
            let hasCar = bookingFlow.selectedCar != nil
            return hasService && hasMaster && hasDate && hasTime && hasCar
        }
    }

    static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "dd MMMM yyyy"
        return f
    }()

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            VStack(spacing: 24) {
                header

                ScrollView {
                    VStack(spacing: 18) {

                        // УСЛУГА
                        Group {
                            if !isAdmin {
                                NavigationLink {
                                    ServicesView()
                                } label: {
                                    editableRow(
                                        title: "Услуга",
                                        value: bookingFlow.selectedServiceTitle,
                                        buttonTitle: bookingFlow.selectedServiceTitle == nil ? "Выбрать" : "Изменить"
                                    )
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button {
                                    showAdminServices = true
                                } label: {
                                    editableRow(
                                        title: "Услуга",
                                        value: bookingFlow.selectedServiceTitle,
                                        buttonTitle: bookingFlow.selectedServiceTitle == nil ? "Выбрать" : "Изменить"
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // МАСТЕР
                        Group {
                            if !isAdmin {
                                NavigationLink {
                                    MasterSelectionView()
                                } label: {
                                    editableRow(
                                        title: "Мастер",
                                        value: bookingFlow.selectedMasterName,
                                        buttonTitle: bookingFlow.selectedMasterName == nil ? "Выбрать" : "Изменить"
                                    )
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button {
                                    if bookingFlow.selectedServiceTitle == nil {
                                        showAdminServices = true
                                    } else {
                                        showAdminMasters = true
                                    }
                                } label: {
                                    editableRow(
                                        title: "Мастер",
                                        value: bookingFlow.selectedMasterName,
                                        buttonTitle: bookingFlow.selectedMasterName == nil ? "Выбрать" : "Изменить"
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // ДАТА И ВРЕМЯ
                        Group {
                            if !isAdmin {
                                NavigationLink {
                                    BookingTimeView(source: .userFromSummary)
                                } label: {
                                    editableRow(
                                        title: "Дата и время",
                                        value: dateTimeText,
                                        buttonTitle: dateTimeText == nil ? "Выбрать" : "Изменить"
                                    )
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button {
                                    if bookingFlow.selectedMasterName == nil {
                                        if bookingFlow.selectedServiceTitle == nil {
                                            showAdminServices = true
                                        } else {
                                            showAdminMasters = true
                                        }
                                    } else {
                                        showAdminTimePicker = true
                                    }
                                } label: {
                                    editableRow(
                                        title: "Дата и время",
                                        value: dateTimeText,
                                        buttonTitle: dateTimeText == nil ? "Выбрать" : "Изменить"
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // Телефон клиента — только для админа
                        if isAdmin {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Телефон клиента")
                                    .typography(AppFont.text)
                                    .foregroundColor(Color("G3"))

                                TextField("Номер телефона", text: $clientPhone)
                                    .keyboardType(.phonePad)
                                    .font(AppFont.roll1.font)
                                    .foregroundColor(Color("B4"))
                                    .padding(.horizontal, 14)
                                    .frame(height: 48)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14).fill(Color("W2"))
                                    )
                            }
                            .padding(.horizontal, 21)
                        }
                    }
                    .padding(.horizontal, 21)
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                }

                Button {
                    handleConfirm()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(isFormComplete ? Color("W2") : Color("G4"))
                        Text(isAdmin ? "Создать запись" : "Записаться")
                            .typography(AppFont.lead2)
                            .foregroundColor(isFormComplete ? Color("B4") : Color("W2"))
                    }
                    .frame(height: 64)
                    .padding(.horizontal, 21)
                    .padding(.bottom, 40)
                }
                .disabled(!isFormComplete)
            }
        }
        .alert(isAdmin ? "Запись создана" : "Заявка отправлена", isPresented: $showSuccessAlert) {
            Button("Ок") {
                Task { @MainActor in
                    if showAdminTimePicker {
                        showAdminTimePicker = false
                        try? await Task.sleep(for: .milliseconds(300))
                    }
                    if showAdminMasters {
                        showAdminMasters = false
                        try? await Task.sleep(for: .milliseconds(200))
                    }
                    if showAdminServices {
                        showAdminServices = false
                        try? await Task.sleep(for: .milliseconds(200))
                    }

                    if let onSuccess { onSuccess() } else { dismiss() }
                }
            }
        } message: {
            Text(isAdmin ? "Клиент добавлен в список записей." : "Мы свяжемся с вами для подтверждения записи.")
        }
        .navigationBarBackButtonHidden(true)
        .fullScreenCover(isPresented: $showAdminServices) {
            NavigationStack {
                ServicesView(onServicePicked: {
                    showAdminServices = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        if bookingFlow.selectedMaster == nil {
                            showAdminMasters = true
                        } else if bookingFlow.selectedDate == nil || bookingFlow.selectedTime == nil {
                            showAdminTimePicker = true
                        }
                    }
                })
                .environmentObject(bookingFlow)
            }
        }
        .fullScreenCover(isPresented: $showAdminMasters) {
            NavigationStack {
                MasterSelectionView(onAdminFinished: {
                    showAdminMasters = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        showAdminTimePicker = true
                    }
                })
                .environmentObject(bookingFlow)
            }
        }
        .fullScreenCover(isPresented: $showAdminTimePicker) {
            BookingTimeView(source: .adminFromSummary)
                .environmentObject(bookingFlow)
        }
    }

    private var dateTimeText: String? {
        if let date = bookingFlow.selectedDate, let time = bookingFlow.selectedTime {
            let d = BookingSummaryView.dateFormatter.string(from: date)
            return "\(d), \(time)"
        }
        return nil
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image("icon_back")
                    .renderingMode(.template)
                    .foregroundColor(Color("W2"))
            }

            Text("Проверьте данные")
                .typography(AppFont.lead1)
                .foregroundColor(Color("W2"))

            Spacer()
        }
        .padding(.horizontal, 21)
        .padding(.top, 24)
    }

    private func editableRow(title: String, value: String?, buttonTitle: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .typography(AppFont.text)
                    .foregroundColor(Color("G3"))

                Text(value ?? "Не выбрано")
                    .typography(AppFont.roll1)
                    .foregroundColor(Color("W2"))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(buttonTitle)
                .typography(AppFont.roll1)
                .foregroundColor(Color("W2"))
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color("B3")))
                .fixedSize()
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color("B1")))
    }

    private func handleConfirm() {
        guard isFormComplete else { return }

        if isAdmin {
            guard
                let service = bookingFlow.selectedService,
                let master = bookingFlow.selectedMaster,
                let date = bookingFlow.selectedDate,
                let time = bookingFlow.selectedTime
            else { return }

            let trimmedPhone = clientPhone.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedPhone.isEmpty else { return }

            bookingFlow.createBookingAsAdmin(
                serviceTitle: "\(service.title) \(service.area)",
                masterName: master.name,
                date: date,
                time: time,
                clientPhone: trimmedPhone,
                price: (nil as Int?),
                carNumber: ""
            )

            showSuccessAlert = true
        } else {
            bookingFlow.confirmCurrentBooking()
            showSuccessAlert = true
        }
    }
}

#Preview {
    NavigationStack {
        BookingSummaryView()
            .environmentObject(BookingFlowState())
            .preferredColorScheme(.dark)
    }
}
