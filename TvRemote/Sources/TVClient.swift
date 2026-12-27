import Foundation
import Network
import Combine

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
        guard let portNum = NWEndpoint.Port(rawValue: UInt16(port)) else {
            return Result(ok: false, status: "ERR bad port", lines: [])
        }
        let conn = NWConnection(host: NWEndpoint.Host(host), port: portNum, using: .tcp)
        let sem = DispatchSemaphore(value: 0)
        let lock = NSLock()
        var response = Result(ok: false, status: "ERR timeout", lines: [])
        var buffer = Data()
        var finished = false
        var startedReceive = false
        var lastWaiting: String = ""

        func finish(_ result: Result) {
            lock.lock()
            if finished { lock.unlock(); return }
            finished = true
            response = result
            lock.unlock()
            conn.cancel()
            sem.signal()
        }
        func parseBuffer(_ data: Data) -> Result { Self.parse(data) }

        conn.stateUpdateHandler = { state in
            switch state {
            case .ready:
                lock.lock()
                let already = startedReceive
                startedReceive = true
                lock.unlock()
                if already { return }
                let payload = (command + "\n").data(using: .utf8) ?? Data()
                conn.send(content: payload, completion: .contentProcessed { error in
                    if error != nil {
                        finish(Result(ok: false, status: "ERR send failed", lines: []))
                    }
                })
                func receiveMore() {
                    conn.receive(minimumIncompleteLength: 1, maximumLength: 512 * 1024) { data, _, isComplete, error in
                        if let data = data { buffer.append(data) }
                        if isComplete || error != nil || buffer.count > 512 * 1024 {
                            finish(parseBuffer(buffer))
                        } else {
                            receiveMore()
                        }
                    }
                }
                receiveMore()
            case .failed:
                finish(Result(ok: false, status: "ERR connect failed (offline / refused)", lines: []))
            case .waiting(let error):
                // Transient until timeout: keeps retrying; report readable reason on timeout.
                lastWaiting = "\(error)"
            default:
                break
            }
        }
        conn.start(queue: .global(qos: .userInitiated))

        if sem.wait(timeout: .now() + timeout) == .timedOut {
            lock.lock()
            if finished { lock.unlock(); return response }
            finished = true
            lock.unlock()
            conn.cancel()
            let detail = lastWaiting.isEmpty ? "timeout" : "timeout (\(lastWaiting))"
            return Result(ok: false, status: "ERR \(detail)", lines: [])
        }
        return response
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

// MARK: - 局域网自动发现（UDP 广播 _tvenv._tcp 同款协议，端口 47892）

final class TVBrowser: ObservableObject {
    @Published var devices: [DiscoveredTV] = []
    @Published var isSearching = false

    private var running = false
    private let queue = DispatchQueue(label: "tvenv.browser", qos: .userInitiated)

    func start() {
        stop()
        isSearching = true
        devices = []
        running = true
        queue.async { [weak self] in
            self?.discoverLoop()
        }
    }

    func stop() {
        running = false
        DispatchQueue.main.async { self.isSearching = false }
    }

    private func broadcasts() -> [String] {
        var list: [String] = ["255.255.255.255"]
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&ifaddr) == 0, let first = ifaddr {
            var ptr: UnsafeMutablePointer<ifaddrs>? = first
            while let cur = ptr {
                let ifa = cur.pointee
                if let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                    let flags = Int32(ifa.ifa_flags)
                    let isUp = (flags & IFF_UP) != 0
                    let isLoopback = (flags & IFF_LOOPBACK) != 0
                    if isUp && !isLoopback, let baddrPtr = ifa.ifa_broadaddr {
                        var baddr = baddrPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
                        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                        var a = baddr.sin_addr
                        if inet_ntop(AF_INET, &a, &buf, socklen_t(INET_ADDRSTRLEN)) != nil {
                            let s = String(cString: buf)
                            if !s.isEmpty && s != "0.0.0.0" && !list.contains(s) {
                                list.append(s)
                            }
                        }
                    }
                }
                ptr = ifa.ifa_next
            }
            freeifaddrs(first)
        }
        return list
    }

    private func discoverLoop() {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        if fd < 0 {
            DispatchQueue.main.async { self.isSearching = false }
            return
        }
        defer { close(fd) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &on, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &on, socklen_t(MemoryLayout<Int32>.size))

        // non-blocking + short receive timeout
        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

        let payload = Array("TVENV_DISCOVER".utf8)
        let targets = broadcasts()
        let deadline = Date().addingTimeInterval(4.5)
        var lastSend = Date.distantPast

        while running && Date() < deadline {
            let now = Date()
            if now.timeIntervalSince(lastSend) > 0.6 {
                lastSend = now
                for t in targets {
                    var addr = sockaddr_in()
                    addr.sin_family = sa_family_t(AF_INET)
                    addr.sin_port = in_port_t(47892).bigEndian
                    if inet_pton(AF_INET, t, &addr.sin_addr) == 1 {
                        _ = withUnsafePointer(to: &addr) {
                            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                                sendto(fd, payload, payload.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                            }
                        }
                    }
                }
            }

            var from = sockaddr_in()
            var fromLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            var buf = [UInt8](repeating: 0, count: 256)
            let n = withUnsafeMutablePointer(to: &from) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    recvfrom(fd, &buf, buf.count, 0, $0, &fromLen)
                }
            }
            if n > 0 {
                let reply = String(bytes: buf[0..<n], encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if reply.hasPrefix("TVENV_HERE") {
                    var hostC = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                    var sin = from.sin_addr
                    let hostStr: String = inet_ntop(AF_INET, &sin, &hostC, socklen_t(INET_ADDRSTRLEN))
                        .map { String(cString: $0) } ?? "\(from.sin_addr)"
                    var port = 47890
                    var name = "TvEnv"
                    if let r = reply.range(of: "port=([0-9]+)", options: .regularExpression) {
                        port = Int(reply[r].replacingOccurrences(of: "port=", with: "")) ?? port
                    }
                    if let r = reply.range(of: "name=([^|]+)", options: .regularExpression) {
                        name = reply[r].replacingOccurrences(of: "name=", with: "")
                    }
                    let dev = DiscoveredTV(name: name, host: hostStr, port: port)
                    DispatchQueue.main.async {
                        if !self.devices.contains(where: { $0.host == dev.host && $0.port == dev.port }) {
                            self.devices.append(dev)
                        }
                    }
                }
            } else {
                usleep(80_000)
            }
        }
        DispatchQueue.main.async { self.isSearching = false }
    }
}
