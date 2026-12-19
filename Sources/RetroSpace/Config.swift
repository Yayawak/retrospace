import Foundation

enum SortMode: String {
    case recent, space, app
}

/// Optional user config at ~/.config/retrospace/config.json. Every key is optional.
struct Config {
    var columns = 4
    var panelWidth: Double = 520
    var maxVisibleRows = 4
    var compact = false
    var sort: SortMode = .recent
    var excludedApps: Set<String> = []
    var preferredApps: [String] = []
    var aliases: [String: String] = [
        "Visual Studio Code": "VS Code",
        "Code": "VS Code",
        "Google Chrome": "Chrome",
        "Brave Browser": "Brave",
        "Microsoft Edge": "Edge",
    ]
    var yabaiPath: String?
    var showMinimized = true
    var showHidden = true
    var sound = true
    var soundVolume: Double = 0.35
    var memory = MemoryConfig()
    var layoutRules: [LayoutRule] = LayoutRule.defaults
    var skhdrc: String?

    init() {}

    init(json: [String: Any]) {
        if let v = json["columns"] as? Int { columns = min(max(v, 2), 6) }
        if let v = json["panelWidth"] as? Double { panelWidth = min(max(v, 360), 1000) }
        if let v = json["maxVisibleRows"] as? Int { maxVisibleRows = min(max(v, 1), 12) }
        if let v = json["compact"] as? Bool { compact = v }
        if let v = json["sort"] as? String, let m = SortMode(rawValue: v.lowercased()) { sort = m }
        if let v = json["excludedApps"] as? [String] { excludedApps = Set(v) }
        if let v = json["preferredApps"] as? [String] { preferredApps = v }
        if let v = json["aliases"] as? [String: String] { aliases.merge(v) { _, new in new } }
        if let v = json["yabaiPath"] as? String, !v.isEmpty { yabaiPath = (v as NSString).expandingTildeInPath }
        if let v = json["showMinimized"] as? Bool { showMinimized = v }
        if let v = json["showHidden"] as? Bool { showHidden = v }
        if let v = json["sound"] as? Bool { sound = v }
        if let v = json["soundVolume"] as? Double { soundVolume = min(max(v, 0), 1) }
        if let v = json["memory"] as? [String: Any] { memory = MemoryConfig(json: v) }
        if let l = json["layout"] as? [String: Any], let r = l["rules"] as? [[String: Any]] {
            layoutRules = r.compactMap(LayoutRule.init(json:))
        }
        if let v = json["skhdrc"] as? String, !v.isEmpty { skhdrc = (v as NSString).expandingTildeInPath }
    }

    func displayName(for app: String) -> String { aliases[app] ?? app }

    /// Explicit path first, then Apple Silicon Homebrew, Intel Homebrew, nix-darwin.
    func resolvedYabaiPath() -> String? {
        let fm = FileManager.default
        let candidates = [yabaiPath, "/opt/homebrew/bin/yabai", "/usr/local/bin/yabai",
                          "/run/current-system/sw/bin/yabai"].compactMap { $0 }
        return candidates.first { fm.isExecutableFile(atPath: $0) }
    }
}

struct MemoryConfig {
    var enabled = true
    var thresholdGB: Double = 1.5            // per app; tuned for an 8 GB Mac
    var perAppGB: [String: Double] = ["Docker VM": 3.0]
    var ignoredApps: Set<String> = []
    var checkIntervalSec: Double = 60
    var cooldownMin: Double = 15
    var alertOnPressure = true

    init() {}

    init(json: [String: Any]) {
        if let v = json["enabled"] as? Bool { enabled = v }
        if let v = json["thresholdGB"] as? Double { thresholdGB = max(v, 0.1) }
        if let v = json["perAppGB"] as? [String: Double] { perAppGB.merge(v) { _, new in new } }
        if let v = json["ignoredApps"] as? [String] { ignoredApps = Set(v) }
        if let v = json["checkIntervalSec"] as? Double { checkIntervalSec = max(v, 15) }
        if let v = json["cooldownMin"] as? Double { cooldownMin = max(v, 1) }
        if let v = json["alertOnPressure"] as? Bool { alertOnPressure = v }
    }
}

/// Reloads the config only when the file's modification date changes (checked on each open).
final class ConfigStore {
    private(set) var current = Config()
    private var lastModified: Date?
    private var loadedOnce = false

    let url: URL = {
        let env = ProcessInfo.processInfo.environment
        let base = env["XDG_CONFIG_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return base.appendingPathComponent("retrospace/config.json")
    }()

    func reloadIfNeeded() {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let mod = attrs?[.modificationDate] as? Date
        if loadedOnce && mod == lastModified { return }
        loadedOnce = true
        lastModified = mod
        guard mod != nil,
              let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            if mod != nil { NSLog("RetroSpace: could not parse \(url.path); using defaults") }
            current = Config()
            return
        }
        current = Config(json: obj)
    }
}
