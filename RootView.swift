import SwiftUI

struct RootView: View {
    @EnvironmentObject var bookingFlow: BookingFlowState
    @State private var showSplash: Bool = true

    var body: some View {
        ZStack {
            if showSplash {
                SplashView()
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            withAnimation { showSplash = false }
                        }
                    }
            } else {
                contentAfterSplash
            }
        }
        .task {
            await bookingFlow.refreshFromServer()
        }
        .overlay(alignment: .bottomTrailing) {
            #if DEBUG
            roleDebugButton
            #endif
        }
    }

    private var contentAfterSplash: some View {
        Group {
            if !bookingFlow.isLoggedIn {
                LoginView()
            } else if !bookingFlow.isProfileCompleted {
                ProfileFormView()
            } else {
                NavigationStack {
                    if bookingFlow.userRole == .admin {
                        AdminTabView()
                    } else {
                        MainTabView()
                    }
                }
            }
        }
    }

    #if DEBUG
    private var roleDebugButton: some View {
        Button {
            withAnimation {
                bookingFlow.userRole = (bookingFlow.userRole == .admin) ? .user : .admin
            }
        } label: {
            Text(bookingFlow.userRole == .admin ? "ADMIN" : "USER")
                .font(.caption2.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.25))
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .padding(.trailing, 16)
        .padding(.bottom, 28)
    }
    #endif
}
