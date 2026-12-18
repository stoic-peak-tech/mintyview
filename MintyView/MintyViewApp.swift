import SwiftUI

@main
struct MintyViewApp: App {
    @StateObject private var store = HomeStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .task {
                    #if DEBUG
                    // Simulator shortcut: set MINTYVIEW_URL and MINTYVIEW_TOKEN in the Xcode scheme.
                    let env = ProcessInfo.processInfo.environment
                    if ConnectionConfig.load() == nil,
                       let u = env["MINTYVIEW_URL"], let t = env["MINTYVIEW_TOKEN"], !u.isEmpty, !t.isEmpty {
                        _ = ConnectionConfig.save(urlString: u, token: t)
                    }
                    #endif
                    store.start()
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: HomeStore

    var body: some View {
        if store.hasConfig {
            TabView {
                DashboardView().tabItem { Label("Home", systemImage: "house.fill") }
                RoomsView().tabItem { Label("Rooms", systemImage: "square.grid.2x2.fill") }
                ScenesView().tabItem { Label("Scenes", systemImage: "sparkles") }
                SettingsView().tabItem { Label("Settings", systemImage: "gearshape.fill") }
            }
        } else {
            SetupView()
        }
    }
}
