import SwiftUI

struct LauncherView: View {
    @EnvironmentObject var store: TVStore
    @State private var filter: FilterMode = .featured

    enum FilterMode: String, CaseIterable {
        case featured = "精选"
        case tvOnly = "TV 专属"
        case all = "全部"
    }

    private var shownApps: [TVApp] {
        switch filter {
        case .featured:
            let pinned = store.apps.filter { $0.pinned }
            return pinned.isEmpty ? store.apps : pinned
        case .tvOnly:
            return store.apps.filter { $0.isTV }
        case .all:
            return store.apps
        }
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    headerCard
                    Picker("筛选", selection: $filter) {
                        ForEach(FilterMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    if store.apps.isEmpty {
                        emptyState
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 14)], spacing: 14) {
                            ForEach(shownApps) { app in
                                appCard(app)
                            }
                        }
                    }
                }
                .padding(18)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("TV 桌面")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        store.refresh()
                    } label: {
                        if store.busy { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                    }
                }
            }
            .onAppear { store.refresh() }
            .refreshable { store.refresh() }
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("在平板上独立运行的 TV 桌面")
                        .font(.headline)
                    Text(store.status.tvActive ? "TV 屏 #\(store.status.tvDisplayId) 正在显示" : "电视未接入 / TV 未启动")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button {
                    store.startTV()
                } label: {
                    Label("回到桌面", systemImage: "house.fill")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.cyan.opacity(0.25))
                        .cornerRadius(10)
                }
            }
            if !store.status.topActivity.isEmpty && !store.status.homeVisible {
                Text("当前应用: \(store.status.topActivity)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(.cyan)
            }
            if !store.online {
                Text(store.host.isEmpty ? "请先在「连接」页设置平板 IP" : "尚未连接到 \(store.host)，下拉重试")
                    .font(.caption)
                    .foregroundColor(.orange)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.07)))
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "tv.slash")
                .font(.system(size: 42))
                .foregroundColor(.secondary)
            Text(store.online ? "暂无应用列表（等待平板返回目录）" : "连接平板后可在此启动 TV 应用")
                .font(.subheadline)
                .foregroundColor(.secondary)
            Button("重新加载") { store.refresh() }
                .buttonStyle(.borderedProminent)
        }
        .padding(.top, 50)
    }

    private func appCard(_ app: TVApp) -> some View {
        Button {
            store.launch(app)
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(LinearGradient(colors: [Color.cyan.opacity(0.28), Color.blue.opacity(0.22)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(height: 78)
                        .overlay(
                            Text(String(app.label.prefix(1)))
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                        )
                    if app.pinned {
                        Image(systemName: "star.fill")
                            .foregroundColor(.yellow)
                            .padding(6)
                    }
                }
                Text(app.label)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .foregroundColor(.white)
                HStack(spacing: 4) {
                    if app.isTV {
                        Text("TV")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.cyan.opacity(0.3))
                            .cornerRadius(4)
                    }
                    if app.autoLaunch {
                        Text("自启")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.3))
                            .cornerRadius(4)
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.06)))
            .contextMenu {
                Button {
                    store.pin(app, on: !app.pinned)
                } label: {
                    Label(app.pinned ? "取消置顶" : "置顶到精选", systemImage: app.pinned ? "star.slash" : "star")
                }
                Button {
                    store.setAuto(app)
                } label: {
                    Label("连接电视后自动启动", systemImage: "play.circle")
                }
            }
        }
        .buttonStyle(.plain)
    }
}
