import SwiftUI

@main
struct SnapScheduleApp: App {

    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
                .onOpenURL { url in
                    appState.handleOpenURL(url)
                }
        }
    }
}
