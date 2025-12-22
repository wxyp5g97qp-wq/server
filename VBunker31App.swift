import SwiftUI
import Combine

@main
struct VBunker31App: App {

    // Один общий объект состояния на всё приложение
    @StateObject private var bookingFlow = BookingFlowState()
    // Единый стор расписаний/слотов
    @StateObject private var scheduleStore = ScheduleStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(bookingFlow)
                .environmentObject(scheduleStore)     // пробрасываем ScheduleStore
                .preferredColorScheme(.dark)
        }
    }
}
