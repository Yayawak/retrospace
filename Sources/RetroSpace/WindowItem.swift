import AppKit
import UniformTypeIdentifiers

/// A selectable card: one yabai window plus the strings we show and search.
struct WindowItem {
    let id: Int
    let pid: pid_t
    let app: String
    let name: String        // alias-resolved app name
    let subtitle: String    // shortened title / project name ("" if none)
    let space: Int
    let display: Int
    let isFocused: Bool
    let isMinimized: Bool
    let isHidden: Bool
    private let haystack: String

    init(_ w: YabaiWindow, config: Config) {
        id = w.id; pid = w.pid; app = w.app
        name = config.displayName(for: w.app)
        space = w.space; display = w.display
        isFocused = w.hasFocus; isMinimized = w.isMinimized; isHidden = w.isHidden
        subtitle = WindowItem.shorten(title: w.title, app: w.app)
        haystack = [w.app, name, w.title, subtitle].joined(separator: " ").lowercased()
    }

    var spaceLabel: String { space > 0 ? "S\(space)" : "S?" }

    // MARK: Search

    /// Every whitespace-separated token must match. `s4` / `d2` match Space / display exactly.
    func matches(_ tokens: [String]) -> Bool {
        tokens.allSatisfy { t in
            if t.count > 1, let n = Int(t.dropFirst()) {
                if t.hasPrefix("s") { return space == n }
                if t.hasPrefix("d") { return display == n }
            }
            return haystack.contains(t)
        }
    }

    static func tokens(_ query: String) -> [String] {
        query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
    }

    // MARK: Title shortening

    private static let editors: Set<String> = [
        "Code", "Visual Studio Code", "Cursor", "Windsurf", "VSCodium", "Zed", "Code - Insiders",
    ]
    private static let appSuffixes = [
        "Google Chrome", "Brave", "Brave Browser", "Microsoft Edge", "Mozilla Firefox", "Firefox",
        "Chromium", "Arc", "Safari", "Visual Studio Code", "Cursor",
    ]

    /// "index.ts — dormitory" → "dormitory" for editors; strips " - Google Chrome" style suffixes.
    static func shorten(title raw: String, app: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("● ") { t.removeFirst(2) }       // VS Code unsaved marker
        for name in [app] + appSuffixes {
            for sep in [" — ", " – ", " - "] where t.hasSuffix(sep + name) {
                t = String(t.dropLast(sep.count + name.count))
            }
        }
        if editors.contains(app), let r = t.range(of: " — ", options: .backwards) {
            t = String(t[r.upperBound...])
        }
        if t == app { t = "" }
        return t
    }

    // MARK: Building and ordering

    static func build(from windows: [YabaiWindow], config: Config, mru: [Int], ownPID: pid_t) -> [WindowItem] {
        let recency = Dictionary(mru.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { a, _ in a })
        let preferred = Dictionary(config.preferredApps.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { a, _ in a })
        let ignoredSubroles: Set<String> = ["AXUnknown", "AXSystemDialog", "AXSystemFloatingWindow"]

        let items = windows.filter { w in
            w.pid != ownPID && !w.app.isEmpty
                && !config.excludedApps.contains(w.app)
                && !ignoredSubroles.contains(w.subrole)
                && (w.frame == .zero || (w.frame.width > 1 && w.frame.height > 1))
                && (config.showMinimized || !w.isMinimized)
                && (config.showHidden || !w.isHidden)
        }.map { WindowItem($0, config: config) }

        let big = Int.max
        func key(_ i: WindowItem) -> (Int, Int, Int, String, Int) {
            let pref = preferred[i.app] ?? preferred[i.name] ?? big
            switch config.sort {
            case .recent: return (recency[i.id] ?? big, pref, i.space, i.name.lowercased(), i.id)
            case .space:  return (i.space, pref, 0, i.name.lowercased(), i.id)
            case .app:    return (pref, 0, 0, i.name.lowercased() + "\u{0}" + String(format: "%04d", i.space), i.id)
            }
        }
        return items.sorted { key($0) < key($1) }
    }

    /// Alt-Tab convention: if the first card is the window you're already in, start on the next one.
    static func defaultSelection(_ items: [WindowItem]) -> Int {
        if items.isEmpty { return -1 }
        if items[0].isFocused && items.count > 1 { return 1 }
        return 0
    }
}

/// App icons, cached per pid. Never captures window contents.
final class IconCache {
    private var cache: [pid_t: NSImage] = [:]
    private lazy var fallback: NSImage = NSWorkspace.shared.icon(for: .applicationBundle)

    func icon(for pid: pid_t) -> NSImage {
        if let i = cache[pid] { return i }
        let img = NSRunningApplication(processIdentifier: pid)?.icon ?? fallback
        if cache.count > 96 { cache.removeAll(keepingCapacity: true) }
        cache[pid] = img
        return img
    }
}
