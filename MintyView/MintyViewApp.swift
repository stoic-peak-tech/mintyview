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
                DashboardView().mintyBackdrop().tabItem { Label("Home", systemImage: "house.fill") }
                RoomsView().mintyBackdrop().tabItem { Label("Rooms", systemImage: "square.grid.2x2.fill") }
                CamerasView().mintyBackdrop().tabItem { Label("Cameras", systemImage: "video.fill") }
                ScenesView().mintyBackdrop().tabItem { Label("Scenes", systemImage: "sparkles") }
                SettingsView().mintyBackdrop().tabItem { Label("Settings", systemImage: "gearshape.fill") }
            }
            .overlay(alignment: .topTrailing) {
                if let b = store.banner {
                    BannerView(banner: b)
                        .padding(.top, 50)
                        .padding(.trailing, 60)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .animation(.easeInOut(duration: 0.35), value: store.banner)
            .fullScreenCover(item: $store.liveView) { req in
                CameraLiveView(entityId: req.entityId, title: req.title, autoDismiss: req.autoDismiss)
                    .environmentObject(store)
            }
        } else {
            SetupView()
        }
    }
}
