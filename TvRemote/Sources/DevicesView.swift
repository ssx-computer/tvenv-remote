import SwiftUI

struct DevicesView: View {
    @EnvironmentObject var store: TVStore
    @EnvironmentObject var browser: TVBrowser
    @Environment(\.openURL) private var openURL

    @State private var hostInput = ""
    @State private var manualConnecting = false
    @State private var statusDetail = ""
    @State private var showScanner = false
    @State private var scanMessage: String?

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("扫码 / 自动发现（同一 WiFi）")) {
                    Button {
                        showScanner = true
                    } label: {
                        Label("扫码连接（扫平板上的二维码）", systemImage: "qrcode.viewfinder")
                    }
                    if let msg = scanMessage {
                        Text(msg).font(.caption).foregroundColor(.green)
                    }
                    HStack {
                        Button {
                            browser.start()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { browser.stop() }
                        } label: {
                            Label("搜索同一 WiFi 下的平板", systemImage: "magnifyingglass")
                        }
                        Spacer()
                        Button("停止") { browser.stop() }
                            .foregroundColor(.secondary)
                    }
                    if browser.devices.isEmpty {
                        Text(browser.isSearching ? "正在搜索..." : "未发现设备，可手动输入 IP")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    ForEach(browser.devices) { dev in
                        Button {
                            store.host = dev.host
                            store.port = dev.port
                            store.refresh()
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(dev.name).font(.headline)
                                    Text("\(dev.host):\(dev.port)").font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                if store.host == dev.host {
                                    Image(systemName: "checkmark.circle.fill").foregroundColor(.cyan)
                                }
                            }
                        }
                    }
                }

                Section(header: Text("手动连接")) {
                    TextField("平板局域网 IP（如 192.168.1.50）", text: $hostInput)
                        .keyboardType(.numbersAndPunctuation)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    TextField("端口", value: Binding(
                        get: { store.port },
                        set: { store.port = $0 }
                    ), format: .number)
                    .keyboardType(.numberPad)

                    Button("保存并连接") {
                        let trimmed = hostInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            store.host = trimmed
                            store.refresh()
                        }
                    }
                    .disabled(hostInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                Section(header: Text("连接状态")) {
                    HStack {
                        Circle()
                            .fill(store.online ? Color.green : Color.red)
                            .frame(width: 10, height: 10)
                        Text(store.online ? "已连接" : "未连接")
                        Spacer()
                        if store.busy { ProgressView() }
                    }
                    if store.online {
                        Text("设备: \(store.status.model) (\(store.status.host))")
                            .font(.caption)
                        Text("IP: \(store.status.ips)")
                            .font(.caption)
                        Text("TV 显示 ID: \(store.status.tvDisplayId)")
                            .font(.caption)
                        Text("当前 TV 应用: \(store.status.homeVisible ? "TV 桌面" : store.status.topActivity)")
                            .font(.caption)
                    }
                    if let toast = store.toast {
                        Text(toast).font(.caption).foregroundColor(.orange)
                    }
                }

                Section(header: Text("安装说明")) {
                    Text("1. 把 97-tv-env.img 放到平板 LineageOS 分区 lineage/addons/ 后重启")
                        .font(.caption)
                    Text("2. 确保 iPhone 与平板在同一局域网，点击上方搜索或手动输入平板 IP")
                        .font(.caption)
                    Text("3. 自动发现依赖 TvDaemon 的 UDP 47892 广播应答；手动 IP 连接始终可用")
                        .font(.caption)
                    Text("4. 首次连接请允许「本地网络」权限；若仍失败，请检查手机与平板是否在同一 WiFi、路由器未开启 AP 隔离，并用平板控制台显示的 IP 手动连接")
                        .font(.caption)
                }
            }
            .navigationTitle("连接 TV 平板")
            .onAppear { hostInput = store.host }
            .sheet(isPresented: $showScanner) {
                QrScanView { text in
                    if store.applyAddress(text) {
                        scanMessage = "已连接到二维码中的平板: \(store.host):\(store.port)"
                        showScanner = false
                    } else {
                        scanMessage = "二维码内容无效: \(text)"
                    }
                }
                .ignoresSafeArea()
            }
        }
    }
}
