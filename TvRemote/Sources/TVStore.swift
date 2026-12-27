import Foundation
import SwiftUI

@MainActor
final class TVStore: ObservableObject {
    @Published var host: String { didSet { UserDefaults.standard.set(host, forKey: "tv_host") } }
    @Published var port: Int { didSet { UserDefaults.standard.set(port, forKey: "tv_port") } }
    @Published var status = TVStatus()
    @Published var apps: [TVApp] = []
    @Published var online = false
    @Published var busy = false
    @Published var toast: String?

    var connected: Bool { online && (status.tvDisplayId > 0 || !status.host.isEmpty) }

    init() {
        let savedHost = UserDefaults.standard.string(forKey: "tv_host") ?? ""
        host = savedHost
        let savedPort = UserDefaults.standard.integer(forKey: "tv_port")
        port = savedPort == 0 ? 47890 : savedPort
    }

    private var client: TVClient { TVClient(host: host, port: port) }

    func refresh() {
        guard !host.isEmpty else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async { [client] in
            let st = client.status()
            let list = st.tvDisplayId >= 0 ? client.apps() : []
            DispatchQueue.main.async {
                self.busy = false
                self.online = st.host != ""
                self.status = st
                if st.tvDisplayId >= 0 { self.apps = list }
                if !self.online { self.toast = "无法连接 \(self.host):\(self.port)，请确认 TV 独立环境已安装并开机运行" }
            }
        }
    }

    func run(_ label: String, _ block: @escaping (TVClient) -> TVClient.Result) {
        busy = true
        DispatchQueue.global(qos: .userInitiated).async { [client] in
            let r = block(client)
            DispatchQueue.main.async {
                self.busy = false
                self.toast = r.ok ? "✓ \(label)" : "✗ \(label): \(r.status)"
                self.refresh()
            }
        }
    }

    func launch(_ app: TVApp) {
        run("已启动 \(app.label)") { $0.launch(app) }
    }

    func key(_ k: TVKey) {
        run("按键 \(k.title)") { $0.sendKey(k) }
    }

    func startTV() {
        run("已启动 TV 桌面") { $0.startTV() }
    }

    func togglePin(_ app: TVApp) {
        refresh()
    }

    func pin(_ app: TVApp, on: Bool) {
        run(on ? "已置顶 \(app.label)" : "已取消置顶 \(app.label)") { $0.pin(app.pkg, on: on) }
    }

    func setAuto(_ app: TVApp?) {
        if let app = app {
            run("连接后自动启动 \(app.label)") { $0.setAuto(app.pkg) }
        } else {
            run("已取消连接自启") { $0.setAuto("") }
        }
    }

    func wifiCast(_ on: Bool) {
        run(on ? "已启动 WiFi 虚拟屏" : "已停止 WiFi 虚拟屏") { $0.wifiStart() }
        _ = on
    }
}

final class TVRemoteAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        true
    }
}
