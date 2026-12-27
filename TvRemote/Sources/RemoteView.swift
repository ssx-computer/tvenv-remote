import SwiftUI

struct RemoteView: View {
    @EnvironmentObject var store: TVStore

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    statusCard

                    VStack(spacing: 8) {
                        Text("方向键")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        // D-pad
                        VStack(spacing: 10) {
                            dpadButton(.dpadUp)
                            HStack(spacing: 10) {
                                dpadButton(.dpadLeft)
                                Button {
                                    store.key(.dpadCenter)
                                } label: {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 28, weight: .semibold))
                                        .frame(width: 84, height: 84)
                                        .background(LinearGradient(colors: [.cyan, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .clipShape(Circle())
                                        .foregroundColor(.white)
                                }
                                .buttonStyle(.plain)
                                dpadButton(.dpadRight)
                            }
                            dpadButton(.dpadDown)
                        }
                    }
                    .padding(.top, 4)

                    HStack(spacing: 16) {
                        pillButton("返回", systemImage: "arrow.uturn.backward", color: .orange) {
                            store.key(.back)
                        }
                        pillButton("TV 桌面", systemImage: "house.fill", color: .blue) {
                            store.startTV()
                        }
                        pillButton("菜单", systemImage: "list.bullet", color: .purple) {
                            store.key(.menu)
                        }
                    }

                    HStack(spacing: 16) {
                        pillButton("音量+", systemImage: "speaker.wave.3.fill", color: .teal) {
                            store.key(.volumeUp)
                        }
                        pillButton("音量-", systemImage: "speaker.wave.1.fill", color: .teal) {
                            store.key(.volumeDown)
                        }
                    }

                    if !store.status.homeVisible && !store.status.topActivity.isEmpty {
                        VStack(spacing: 8) {
                            Text("TV 当前正在显示")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(store.status.topActivity)
                                .font(.system(.subheadline, design: .monospaced))
                                .padding(10)
                                .frame(maxWidth: .infinity)
                                .background(Color.white.opacity(0.08))
                                .cornerRadius(10)
                        }
                    }
                }
                .padding(20)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("TV 遥控器")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if store.busy { ProgressView() }
                }
            }
            .onAppear { store.refresh() }
            .refreshable { store.refresh() }
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(store.online ? Color.green : Color.red)
                    .frame(width: 10, height: 10)
                Text(store.online ? "已连接 \(store.status.model)" : (store.host.isEmpty ? "未设置平板 IP" : "未连接 \(store.host)"))
                    .font(.headline)
                Spacer()
                Text(store.status.tvActive ? "TV 屏 #\(store.status.tvDisplayId)" : "TV 未启动")
                    .font(.caption)
                    .foregroundColor(store.status.tvActive ? .cyan : .secondary)
            }
            if store.status.tvActive {
                Text("分辨率: \(store.status.width) x \(store.status.height)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            if let toast = store.toast {
                Text(toast)
                    .font(.caption)
                    .foregroundColor(toast.hasPrefix("✓") ? .green : .orange)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.07)))
    }

    private func dpadButton(_ key: TVKey) -> some View {
        Button {
            store.key(key)
        } label: {
            Image(systemName: systemImage(key))
                .font(.system(size: 26, weight: .semibold))
                .frame(width: 84, height: 56)
                .background(Color.white.opacity(0.12))
                .cornerRadius(16)
                .foregroundColor(.white)
        }
        .buttonStyle(.plain)
    }

    private func pillButton(_ title: String, systemImage: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .semibold))
                Text(title)
                    .font(.caption)
                    .fontWeight(.medium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(color.opacity(0.22))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.6), lineWidth: 1))
            .cornerRadius(14)
            .foregroundColor(.white)
        }
        .buttonStyle(.plain)
    }

    private func systemImage(_ key: TVKey) -> String {
        switch key {
        case .dpadUp: return "chevron.up"
        case .dpadDown: return "chevron.down"
        case .dpadLeft: return "chevron.left"
        case .dpadRight: return "chevron.right"
        default: return "circle"
        }
    }
}
