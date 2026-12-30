import SwiftUI

@main
struct ReadJournalApp: App {
    @StateObject private var app = AppState()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(app)
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                    app.refresh()
                }
        }
    }
}
