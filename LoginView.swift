import Foundation
import SwiftUI
import UIKit

struct LoginView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState

    @State private var phone: String = ""

    @State private var isLoading: Bool = false
    @State private var errorText: String? = nil

    // Call-auth state
    @State private var callTo: String? = nil
    @State private var sessionId: UUID? = nil
    @State private var statusText: String? = nil

    // чтобы можно было отменить ожидание, если пользователь нажал "Войти" снова
    @State private var pollTask: Task<Void, Never>? = nil

    var body: some View {
        ZStack {
            Color("BackgroundPrimary").ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {

                Text("Вход")
                    .typography(AppFont.lead1)
                    .foregroundColor(Color("W2"))
                    .padding(.top, 24)

                Text("Введите номер телефона. Мы выполним вход через звонок.")
                    .typography(AppFont.text)
                    .foregroundColor(Color("G3"))

                TextField("+7...", text: $phone)
                    .keyboardType(.phonePad)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .font(AppFont.roll1.font)
                    .foregroundColor(Color("B4"))
                    .padding(.horizontal, 16)
                    .frame(height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color("W2"))
                    )

                if let statusText {
                    Text(statusText)
                        .typography(AppFont.text)
                        .foregroundColor(Color("G3"))
                }

                if let errorText {
                    Text(errorText)
                        .typography(AppFont.icon)
                        .foregroundColor(Color.red)
                }

                // ОДНА КНОПКА
                Button {
                    Task { await loginByCallAuto() }
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(canLogin ? Color("W2") : Color("G4"))

                        if isLoading {
                            ProgressView().tint(Color("B4"))
                        } else {
                            Text("Войти")
                                .typography(AppFont.lead2)
                                .foregroundColor(canLogin ? Color("B4") : Color("W2"))
                        }
                    }
                    .frame(height: 56)
                }
                .buttonStyle(.plain)
                .disabled(!canLogin || isLoading || sessionId != nil)

                // Показываем номер, когда уже получили callTo
                if let callTo {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Позвони на номер:")
                            .typography(AppFont.text)
                            .foregroundColor(Color("G3"))

                        Text(callTo)
                            .typography(AppFont.lead2)
                            .foregroundColor(Color("W2"))

                        Button {
                            callNumber(callTo)
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color("W2"))
                                Text("Позвонить")
                                    .typography(AppFont.lead2)
                                    .foregroundColor(Color("B4"))
                            }
                            .frame(height: 56)
                        }
                        .buttonStyle(.plain)

                        // Необязательно, но удобно
                        Button {
                            cancelWaiting()
                            statusText = "Ожидание отменено. Нажми «Войти», чтобы начать заново."
                        } label: {
                            Text("Отменить ожидание")
                                .typography(AppFont.text)
                                .foregroundColor(Color("G3"))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }
                    .padding(.top, 6)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 21)
        }
        .onDisappear {
            cancelWaiting()
        }
    }

    private var canLogin: Bool {
        !phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - One button flow

    @MainActor
    private func loginByCallAuto() async {
        errorText = nil
        statusText = nil
        isLoading = true
        defer { isLoading = false }

        // если уже ждали — отменяем
        cancelWaiting()

        // сброс старой сессии
        callTo = nil
        sessionId = nil

        let trimmedPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            statusText = "Создаём сессию…"
            let start = try await APIClient.shared.callAuthStart(phone: trimmedPhone)

            callTo = start.callTo
            sessionId = start.sessionId
            statusText = "Сессия создана. Позвони на номер выше — я жду подтверждение…"

            // запускаем ожидание в отдельной Task, чтобы UI не блокировался
            let sid = start.sessionId
            pollTask = Task { [weak bookingFlow] in
                do {
                    let st = try await APIClient.shared.waitForCallAuthToken(sessionId: sid)

                    await MainActor.run {
                        self.statusText = "Подтверждено. Входим…"
                    }

                    if let user = st.user {
                        await MainActor.run {
                            bookingFlow?.applyUser(from: user)
                            bookingFlow?.userPhone = user.phone
                            bookingFlow?.isLoggedIn = true
                        }
                    } else {
                        await MainActor.run {
                            bookingFlow?.isLoggedIn = true
                        }
                    }

                    if let bookingFlow {
                        await bookingFlow.completeLoginAndBootstrap()
                    }

                } catch is CancellationError {
                    // пользователь перезапустил вход — не показываем ошибку
                    await MainActor.run {
                        self.errorText = nil
                    }
                } catch {
                    await MainActor.run {
                        self.errorText = humanError(error)
                        self.statusText = nil
                    }
                }
            }

        } catch {
            self.errorText = humanError(error)
            self.statusText = nil
        }
    }

    @MainActor
    private func cancelWaiting() {
        pollTask?.cancel()
        pollTask = nil
    }

    // MARK: - Helpers

    private func humanError(_ error: Error) -> String {
        if let apiError = error as? APIError {
            return apiError.message
        }
        return error.localizedDescription
    }

    private func callNumber(_ phone: String) {
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        guard let url = URL(string: "tel://\(digits)") else { return }
        UIApplication.shared.open(url)
    }
}
