import AppKit

struct SystemMemory {
    var total: UInt64 = 0
    var used: UInt64 = 0          // ≈ Activity Monitor "Memory Used": app + wired + compressed
    var swapUsed: UInt64 = 0
    var pressure: Int32 = 1       // 1 normal, 2 warning, 4 critical (kern.memorystatus_vm_pressure_level)

    var pressureText: String { pressure >= 4 ? "critical" : pressure >= 2 ? "warning" : "normal" }
    var summary: String {
        "RAM \(gb(used))/\(gb(total)) · pressure \(pressureText) · swap \(gb(swapUsed))"
    }
}

struct AppMemory {
    let name: String
    var bytes: UInt64
    var pids: [pid_t]
}

func gb(_ bytes: UInt64) -> String {
    let g = Double(bytes) / 1_073_741_824
    return g >= 1 ? String(format: "%.1f GB", g) : String(format: "%.0f MB", Double(bytes) / 1_048_576)
}

/// On-demand readings. No libproc/private API: sysctl, host_statistics64 and one `ps` call.
enum MemoryProbe {
    private static func readSysctl<T>(_ name: String, _ value: inout T) -> Bool {
        var size = MemoryLayout<T>.size
        return sysctlbyname(name, &value, &size, nil, 0) == 0
    }

    static func system() -> SystemMemory {
        var m = SystemMemory()
        var total: UInt64 = 0
        if readSysctl("hw.memsize", &total) { m.total = total }
        var level: Int32 = 1
        if readSysctl("kern.memorystatus_vm_pressure_level", &level) { m.pressure = level }

        // struct xsw_usage { u64 total, avail, used; u32 pagesize; boolean_t encrypted } → used at byte 16
        var swap = [UInt8](repeating: 0, count: 32)
        var size = swap.count
        if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0, size >= 24 {
            m.swapUsed = swap.withUnsafeBytes { $0.load(fromByteOffset: 16, as: UInt64.self) }
        }

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        if kr == KERN_SUCCESS {
            var page: vm_size_t = 0
            _ = host_page_size(mach_host_self(), &page)
            let app = UInt64(stats.internal_page_count) &- UInt64(stats.purgeable_count)
            let pages = app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
            m.used = pages * UInt64(page)
        }
        return m
    }

    /// Resident memory grouped by owning app (helpers like "Google Chrome Helper (Renderer)" roll up).
    static func apps(minBytes: UInt64 = 40 << 20) -> [AppMemory] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-axo", "pid=,rss=,comm="]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()

        let dockerRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.docker.docker").isEmpty
        var groups: [String: AppMemory] = [:]
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, let pid = pid_t(parts[0]), let rssKB = UInt64(parts[1]) else { continue }
            let path = String(parts[2])
            guard let name = groupName(path: path, dockerRunning: dockerRunning) else { continue }
            groups[name, default: AppMemory(name: name, bytes: 0, pids: [])].bytes += rssKB * 1024
            groups[name]?.pids.append(pid)
        }
        return groups.values.filter { $0.bytes >= minBytes }.sorted { $0.bytes > $1.bytes }
    }

    static func groupName(path: String, dockerRunning: Bool) -> String? {
        if path.contains("Virtualization.VirtualMachine") || path.contains("com.docker.virtualization")
            || path.hasSuffix("/qemu-system-aarch64") {
            return dockerRunning ? "Docker VM" : "Virtual Machine"
        }
        if let r = path.range(of: ".app/") ?? path.range(of: ".app", options: .backwards) {
            let base = (String(path[..<r.lowerBound]) as NSString).lastPathComponent
            if path.hasPrefix("/System/") && !path.hasPrefix("/System/Applications/") { return nil }
            return base
        }
        for p in ["/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/", "/Library/Apple/"] where path.hasPrefix(p) {
            return nil
        }
        return (path as NSString).lastPathComponent
    }

    /// Graceful quit for apps (like ⌘Q), SIGTERM for plain processes (node, docker CLI…).
    static func quit(_ app: AppMemory) -> String {
        let name = app.name == "Docker VM" ? "Docker" : app.name
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.localizedName == name || $0.bundleURL?.deletingPathExtension().lastPathComponent == name
                || (name == "Docker" && $0.bundleIdentifier == "com.docker.docker")
        }
        if !running.isEmpty {
            running.forEach { $0.terminate() }
            return "Asked \(name) to quit"
        }
        for pid in app.pids { kill(pid, SIGTERM) }
        return "Sent SIGTERM to \(app.pids.count) \(name) process(es)"
    }
}

struct MemoryAlert {
    let app: AppMemory?
    let threshold: UInt64
    let system: SystemMemory
    let reason: String
}

/// Background watcher. Event-driven for system pressure (kernel DispatchSource), plus one
/// coalesced check every `checkIntervalSec` (a single `ps`, a few ms) for per-app thresholds.
final class MemoryMonitor {
    var onAlert: ((MemoryAlert) -> Void)?
    private var config = MemoryConfig()
    private let queue = DispatchQueue(label: "retrospace.memory", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var pressureSource: DispatchSourceMemoryPressure?
    private var lastAlert: [String: (date: Date, bytes: UInt64)] = [:]
    private let defaults = UserDefaults.standard

    var ignored: Set<String> {
        Set(defaults.stringArray(forKey: "ignoredMemoryApps") ?? []).union(config.ignoredApps)
    }

    var silencedUntil: Date? {
        let t = defaults.double(forKey: "memorySilencedUntil")
        return t > Date().timeIntervalSince1970 ? Date(timeIntervalSince1970: t) : nil
    }

    func threshold(for name: String) -> UInt64 {
        UInt64((config.perAppGB[name] ?? config.thresholdGB) * 1_073_741_824)
    }

    func configure(_ c: MemoryConfig) {
        let changed = c.enabled != config.enabled || c.checkIntervalSec != config.checkIntervalSec || timer == nil
        config = c
        guard changed else { return }
        stop()
        guard c.enabled else { return }

        let t = DispatchSource.makeTimerSource(queue: queue)
        let interval = max(c.checkIntervalSec, 15)
        t.schedule(deadline: .now() + interval, repeating: interval, leeway: .seconds(10))
        t.setEventHandler { [weak self] in self?.check(reason: nil) }
        t.resume()
        timer = t

        let p = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: queue)
        p.setEventHandler { [weak self] in
            guard let self, let src = self.pressureSource, self.config.alertOnPressure else { return }
            self.check(reason: src.data.contains(.critical) ? "Memory pressure: CRITICAL" : "Memory pressure: warning")
        }
        p.resume()
        pressureSource = p
    }

    func stop() {
        timer?.cancel(); timer = nil
        pressureSource?.cancel(); pressureSource = nil
    }

    func toggleIgnore(_ name: String) -> Bool {
        var list = Set(defaults.stringArray(forKey: "ignoredMemoryApps") ?? [])
        let nowIgnored = !list.contains(name)
        if nowIgnored { list.insert(name) } else { list.remove(name) }
        defaults.set(Array(list).sorted(), forKey: "ignoredMemoryApps")
        return nowIgnored
    }

    func silence(hours: Double) {
        defaults.set(Date().addingTimeInterval(hours * 3600).timeIntervalSince1970, forKey: "memorySilencedUntil")
    }

    func unsilence() { defaults.removeObject(forKey: "memorySilencedUntil") }

    private func check(reason: String?) {
        if silencedUntil != nil { return }
        let sys = MemoryProbe.system()
        let apps = MemoryProbe.apps()
        let ignored = self.ignored
        let now = Date()
        let cooldown = config.cooldownMin * 60

        func due(_ a: AppMemory) -> Bool {
            guard let last = lastAlert[a.name] else { return true }
            return now.timeIntervalSince(last.date) > cooldown || Double(a.bytes) > Double(last.bytes) * 1.25
        }

        var alert: MemoryAlert?
        if let offender = apps.first(where: { !ignored.contains($0.name) && $0.bytes > threshold(for: $0.name) && due($0) }) {
            alert = MemoryAlert(app: offender, threshold: threshold(for: offender.name), system: sys,
                                reason: reason ?? "\(offender.name) is over its limit")
        } else if let reason {
            let top = apps.first { !ignored.contains($0.name) }
            if lastAlert["__pressure"].map({ now.timeIntervalSince($0.date) > cooldown }) ?? true {
                lastAlert["__pressure"] = (now, 0)
                alert = MemoryAlert(app: top, threshold: top.map { threshold(for: $0.name) } ?? 0, system: sys, reason: reason)
            }
        }
        guard let alert else { return }
        if let a = alert.app { lastAlert[a.name] = (now, a.bytes) }
        DispatchQueue.main.async { [weak self] in self?.onAlert?(alert) }
    }
}
