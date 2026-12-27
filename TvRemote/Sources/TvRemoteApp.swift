import SwiftUI

@main
struct TvRemoteApp: App {
    @StateObject private var store = TVStore()
    @StateObject private var browser = TVBrowser()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(browser)
                .tint(.cyan)
                .preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: TVStore

    var body: some View {
        TabView {
            RemoteView()
                .tabItem { Label("遥控器", systemImage: "circle.grid.cross") }
            LauncherView()
                .tabItem { Label("TV 桌面", systemImage: "tv") }
            DevicesView()
                .tabItem { Label("连接", systemImage: "wifi") }
        }
        .onAppear { if !store.host.isEmpty { store.refresh() } }
    }
}
