import Foundation
import Network

// MARK: - TV 独立环境协议（与 Android TvDaemon 对应）

struct TVStatus: Equatable {
    var host: String = ""
    var model: String = ""
    var ips: String = ""
    var tvDisplayId: Int = -1
    var boundDescriptor: String = ""
    var wifiCastRunning: Bool = false
    var injectReady: Bool = false
    var width: Int = 0
    var height: Int = 0
    var topActivity: String = ""
    var homeVisible: Bool = true

    var tvActive: Bool { tvDisplayId > 0 }
}

struct TVApp: Identifiable, Equatable {
    var label: String
    var pkg: String
    var cls: String
    var isTV: Bool
    var pinned: Bool
    var autoLaunch: Bool
    var id: String { pkg }
    var component: String { "\(pkg)/\(cls)" }
}

enum TVKey: Int {
    case dpadUp = 19
    case dpadDown = 20
    case dpadLeft = 21
    case dpadRight = 22
    case dpadCenter = 23
    case back = 4
    case home = 3
    case menu = 82
    case volumeUp = 24
    case volumeDown = 25
    case power = 26

    var title: String {
        switch self {
        case .dpadUp: return "上"
        case .dpadDown: return "下"
        case .dpadLeft: return "左"
        case .dpadRight: return "右"
        case .dpadCenter: return "确定"
        case .back: return "返回"
        case .home: return "桌面"
        case .menu: return "菜单"
        case .volumeUp: return "音量+"
        case .volumeDown: return "音量-"
        case .power: return "电源"
        }
    }
}

struct DiscoveredTV: Identifiable, Hashable {
    let name: String
    let host: String
    let port: Int
    var id: String { "\(host):\(port)" }
}

final class TVClient {
    let host: String
    let port: Int

    init(host: String, port: Int = 47890) {
        self.host = host
        self.port = port
    }

    struct Result {
        let ok: Bool
        let status: String
        let lines: [String]
    }

    func send(_ command: String, timeout: TimeInterval = 3.0) -> Result {
        let conn = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: UInt16(port)) ?? 47890, using: .tcp)
        let sem = DispatchSemaphore(value: 0)
        var response = Result(ok: false, status: "ERR timeout", lines: [])
        var buffer = Data()

        conn.stateUpdateHandler = { state in
            switch state {
            case .ready:
                let payload = (command + "\n").data(using: .utf8) ?? Data()
                conn.send(content: payload, completion: .contentProcessed { error in
                    if error != nil {
                        response = Result(ok: false, status: "ERR send failed", lines: [])
                        conn.cancel()
                        sem.signal()
                    }
                })
                conn.receive(minimumIncompleteLength: 1, maximumLength: 512 * 1024) { data, _, isComplete, error in
                    if let data = data { buffer.append(data) }
                    if isComplete || buffer.count > 512 * 1024 {
                        response = Self.parse(buffer)
                        conn.cancel()
                        sem.signal()
                    } else if error != nil {
                        response = Self.parse(buffer)
                        conn.cancel()
                        sem.signal()
                    } else {
                        // continue receiving in a loop
                        Self.receiveLoop(conn, buffer: &buffer) { final in
                            response = Self.parse(final)
                            conn.cancel()
                            sem.signal()
                        }
                    }
                }
            case .failed:
                response = Result(ok: false, status: "ERR connect failed", lines: [])
                conn.cancel()
                sem.signal()
            default:
                break
            }
        }
        conn.start(queue: .global(qos: .userInitiated))

        if sem.wait(timeout: .now() + timeout) == .timedOut {
            conn.cancel()
            return Result(ok: false, status: "ERR timeout", lines: [])
        }
        return response
    }

    private static func receiveLoop(_ conn: NWConnection, buffer: inout Data, completion: @escaping (Data) -> Void) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 512 * 1024) { data, _, _, error in
            if let data = data { buffer.append(data) }
            if error != nil || buffer.count > 512 * 1024 || (data?.isEmpty ?? true) {
                completion(buffer)
            } else {
                receiveLoop(conn, buffer: &buffer, completion: completion)
            }
        }
    }

    private static func parse(_ data: Data) -> Result {
        let text = String(data: data, encoding: .utf8) ?? ""
        let all = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var status = "ERR empty"
        var lines: [String] = []
        for line in all {
            if line == "__END__" { break }
            if status == "ERR empty" {
                status = line
            } else {
                lines.append(line)
            }
        }
        return Result(ok: status.hasPrefix("OK"), status: status, lines: lines)
    }

    func status() -> TVStatus {
        var st = TVStatus()
        let r = send("STATUS")
        guard r.ok else { return st }
        for line in r.lines {
            guard let eq = line.firstIndex(of: "=") else { continue }
            let k = String(line[..<eq])
            let v = String(line[line.index(after: eq)...])
            switch k {
            case "host": st.host = v
            case "model": st.model = v
            case "ips": st.ips = v
            case "tv_display_id": st.tvDisplayId = Int(v) ?? -1
            case "bound_descriptor": st.boundDescriptor = v
            case "wifi_cast_running": st.wifiCastRunning = (v == "true")
            case "inject_ready": st.injectReady = (v == "true")
            default: break
            }
        }
        let s = send("TV_STATE")
        if s.ok {
            for line in s.lines {
                guard let eq = line.firstIndex(of: "=") else { continue }
                let k = String(line[..<eq])
                let v = String(line[line.index(after: eq)...])
                switch k {
                case "tv_display_id": st.tvDisplayId = Int(v) ?? st.tvDisplayId
                case "bound_descriptor": st.boundDescriptor = v
                case "wifi_cast_running": st.wifiCastRunning = (v == "true")
                case "width": st.width = Int(v) ?? 0
                case "height": st.height = Int(v) ?? 0
                case "top_activity": st.topActivity = v
                case "home_visible": st.homeVisible = (v == "true")
                default: break
                }
            }
        }
        return st
    }

    func apps() -> [TVApp] {
        let r = send("APPS", timeout: 8.0)
        guard r.ok else { return [] }
        var out: [TVApp] = []
        for line in r.lines where line.hasPrefix("APP|") {
            var fields: [String: String] = [:]
            for part in line.split(separator: "|") {
                if let eq = part.firstIndex(of: "=") {
                    fields[String(part[..<eq])] = String(part[part.index(after: eq)...])
                }
            }
            guard let pkg = fields["pkg"], !pkg.isEmpty else { continue }
            out.append(TVApp(
                label: fields["label"] ?? pkg,
                pkg: pkg,
                cls: fields["cls"] ?? "",
                isTV: fields["tv"] == "1",
                pinned: fields["pinned"] == "1",
                autoLaunch: fields["auto"] == "1"
            ))
        }
        return out
    }

    func startTV() -> Result { send("LAUNCH_HOME \(displayOrZero())") }
    func launch(_ app: TVApp) -> Result { send("LAUNCH \(displayOrZero()) \(app.component)") }
    func sendKey(_ key: TVKey) -> Result {
        send("KEY \(displayOrZero()) \(key.rawValue)")
    }
    func pin(_ pkg: String, on: Bool) -> Result {
        let r = send("PIN_APP \(pkg) \(on ? "1" : "0")")
        if r.ok { usleep(350_000); _ = send("REFRESH_APPS", timeout: 5.0) }
        return r
    }
    func setAuto(_ pkg: String) -> Result {
        let r = send("SET_AUTO \(pkg.isEmpty ? "none" : pkg)")
        if r.ok { usleep(350_000); _ = send("REFRESH_APPS", timeout: 5.0) }
        return r
    }
    func wifiStart() -> Result { send("WIFI_START 1280 720 30 4000000") }
    func wifiStop() -> Result { send("WIFI_STOP") }
    func applySettings() -> Result { send("APPLY_SETTINGS") }

    private func displayOrZero() -> Int {
        let r = send("TV_STATE")
        if r.ok {
            for line in r.lines {
                if let eq = line.firstIndex(of: "="), line[..<eq] == "tv_display_id" {
                    return Int(line[line.index(after: eq)...]) ?? -1
                }
            }
        }
        return -1
    }
}

// MARK: - Bonjour 局域网自动发现（_tvenv._tcp）

final class TVBrowser: ObservableObject {
    @Published var devices: [DiscoveredTV] = []
    @Published var isSearching = false

    private var browser: NWBrowser?

    func start() {
        stop()
        isSearching = true
        devices = []
        let params = NWParameters()
        params.includePeerToPeer = true
        let b = NWBrowser(for: .bonjour(type: "_tvenv._tcp", domain: nil), using: params)
        self.browser = b
        b.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            // Rebuild list: resolve all found services
            for result in results {
                if case let .service(name, _, _, _) = result.endpoint {
                    self.resolve(name: name, endpoint: result.endpoint)
                }
            }
        }
        b.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                DispatchQueue.main.async { self?.isSearching = false }
            }
        }
        b.start(queue: .global(qos: .userInitiated))
    }

    private func resolve(name: String, endpoint: NWEndpoint) {
        let conn = NWConnection(to: endpoint, using: .tcp)
        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                defer { conn.cancel() }
                guard let remote = conn.currentPath?.remoteEndpoint,
                      case let .hostPort(host, port) = remote else { return }
                let hostStr = "\(host)".split(separator: "%").first.map(String.init) ?? "\(host)"
                let dev = DiscoveredTV(name: name, host: hostStr, port: Int(port.rawValue))
                DispatchQueue.main.async {
                    guard let self else { return }
                    if !self.devices.contains(where: { $0.host == dev.host && $0.port == dev.port }) {
                        self.devices.append(dev)
                    }
                }
            case .failed:
                conn.cancel()
            default:
                break
            }
        }
        conn.start(queue: .global(qos: .userInitiated))
    }

    func stop() {
        browser?.cancel()
        browser = nil
        isSearching = false
    }
}
