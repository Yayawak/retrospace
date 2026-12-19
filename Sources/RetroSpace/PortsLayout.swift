import AppKit

// MARK: - Dev ports

struct PortEntry {
    let port: Int
    let pid: pid_t
    let process: String
    var cwd: String = ""
    var project: String { cwd.isEmpty ? "" : (cwd as NSString).lastPathComponent }
}

/// Listening TCP sockets of *your* processes via /usr/sbin/lsof. Runs only when the Ports tab opens.
enum PortScanner {
    private static func lsof(_ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return "" }
        let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 3, execute: killer)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        killer.cancel()
        return String(decoding: data, as: UTF8.self)
    }

    static func scan() -> [PortEntry] {
        var entries: [PortEntry] = []
        var seen = Set<String>()
        var pid: pid_t = 0, cmd = ""
        for line in lsof(["-nP", "-iTCP", "-sTCP:LISTEN", "-Fpcn"]).split(separator: "\n") {
            guard let tag = line.first else { continue }
            let value = String(line.dropFirst())
            switch tag {
            case "p": pid = pid_t(value) ?? 0
            case "c": cmd = value
            case "n":
                guard let colon = value.lastIndex(of: ":"), let port = Int(value[value.index(after: colon)...]) else { continue }
                if seen.insert("\(pid):\(port)").inserted { entries.append(PortEntry(port: port, pid: pid, process: cmd)) }
            default: break
            }
        }
        guard !entries.isEmpty else { return [] }
        // One more lsof for working directories → project names.
        let pids = Set(entries.map(\.pid)).map { String($0) }.joined(separator: ",")
        var cwd: [pid_t: String] = [:]
        var cur: pid_t = 0
        for line in lsof(["-a", "-d", "cwd", "-p", pids, "-Fpn"]).split(separator: "\n") {
            if line.first == "p" { cur = pid_t(line.dropFirst()) ?? 0 }
            if line.first == "n" { cwd[cur] = String(line.dropFirst()) }
        }
        for i in entries.indices { entries[i].cwd = cwd[entries[i].pid] ?? "" }
        return entries.sorted { $0.port < $1.port }
    }
}

// MARK: - Space layout

/// "Arrange" rule: windows of `apps` (optionally whose title contains `title`) belong on `space`.
struct LayoutRule {
    let apps: [String]          // alternatives, compared case-insensitively to yabai app or alias
    let title: String?
    let space: String           // "first", "last", or a number

    init(_ apps: [String], title: String? = nil, space: String) {
        self.apps = apps; self.title = title; self.space = space
    }

    init?(json: [String: Any]) {
        let app = json["app"]
        if let a = app as? String { apps = a.components(separatedBy: "|") }
        else if let a = app as? [String] { apps = a }
        else { return nil }
        title = json["title"] as? String
        if let s = json["space"] as? String { space = s }
        else if let n = json["space"] as? Int { space = String(n) }
        else { return nil }
    }

    func matches(_ w: YabaiWindow, alias: String) -> Bool {
        let names = [w.app.lowercased(), alias.lowercased()]
        guard apps.contains(where: { names.contains($0.lowercased()) }) else { return false }
        if let t = title, !t.isEmpty { return w.title.lowercased().contains(t.lowercased()) }
        return true
    }

    func target(spaceCount: Int) -> Int? {
        switch space.lowercased() {
        case "first": return 1
        case "last": return spaceCount
        default:
            guard let n = Int(space) else { return nil }
            return n < 0 ? spaceCount + 1 + n : n      // -1 = last, -2 = second to last
        }
    }

    var label: String { apps.joined(separator: "|") + (title.map { " [\($0)]" } ?? "") }

    /// Built around the user's skhd Space keys (lshift+lctrl): bottom row n m , . / = S1–5,
    /// home row h j k l ; = S6–10 (main work), top row y u i o p [ = S11–16.
    static let defaults: [LayoutRule] = [
        LayoutRule(["Spotify"], space: "1"),
        LayoutRule(["iTerm2", "kitty"], space: "3"),
        LayoutRule(["Brave Browser"], space: "5"),
        LayoutRule(["Google Chrome"], space: "6"),
        LayoutRule(["Code", "Visual Studio Code"], title: "dormitory", space: "7"),
        LayoutRule(["Claude"], space: "8"),
        LayoutRule(["Code", "Visual Studio Code"], title: "FinGuy", space: "9"),
        LayoutRule(["Codex"], space: "10"),
        LayoutRule(["Docker", "Docker Desktop"], space: "last"),
    ]
}

struct LayoutMove {
    let window: YabaiWindow
    let target: Int
    let rule: String
    var inPlace: Bool { window.space == target }
}

enum LayoutPlanner {
    static func plan(windows: [YabaiWindow], spaceCount: Int, rules: [LayoutRule], config: Config) -> (moves: [LayoutMove], notes: [String]) {
        var moves: [LayoutMove] = []
        var notes: [String] = []
        for w in windows where !w.app.isEmpty && !w.isMinimized {
            guard let rule = rules.first(where: { $0.matches(w, alias: config.displayName(for: w.app)) }) else { continue }
            guard let t = rule.target(spaceCount: spaceCount), t >= 1 else { continue }
            if t > spaceCount { notes.append("\(rule.label): space \(t) doesn't exist (you have \(spaceCount))"); continue }
            moves.append(LayoutMove(window: w, target: t, rule: rule.label))
        }
        moves.sort { ($0.inPlace ? 1 : 0, $0.target, $0.window.app) < ($1.inPlace ? 1 : 0, $1.target, $1.window.app) }
        return (moves, notes)
    }
}
