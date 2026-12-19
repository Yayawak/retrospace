import Foundation

/// One hotkey parsed from skhdrc.
struct SkhdBinding {
    let mods: [String]      // as written, lowercased: ["lshift", "lctrl"]
    let key: String         // literal: "j", "0x2B", "return"
    let command: String
    let section: String
    let note: String
    let line: Int

    var keyID: String? { Skhd.keyID(key) }
    var modGroup: String { mods.sorted().joined(separator: "+") }
    var isNavigation: Bool { command.contains("--focus") }
    var description: String { Skhd.describe(command) }
    var glyph: String { Skhd.glyph(command) }
    var chord: String { Skhd.chord(mods: mods, key: key) }
}

enum Skhd {
    static func configPath(override: String?) -> String? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let xdg = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"] ?? "\(home)/.config"
        return [override, "\(xdg)/skhd/skhdrc", "\(home)/.skhdrc"].compactMap { $0 }
            .first { fm.fileExists(atPath: $0) }
    }

    private static let bindingRegex = try! NSRegularExpression(
        pattern: #"^\s*([A-Za-z_]+(?:\s*\+\s*[A-Za-z_]+)*)\s*-\s*([^\s:]+)\s*:\s*(.*)$"#)

    /// `# heading` lines start a section; `#!`/`#?` comments become a note for the next binding.
    static func parse(_ text: String) -> [SkhdBinding] {
        var out: [SkhdBinding] = []
        var section = "General"
        var note = ""
        let lines = text.components(separatedBy: .newlines)
        var i = 0
        while i < lines.count {
            let lineNo = i + 1
            var line = lines[i]
            i += 1
            while line.hasSuffix("\\"), i < lines.count {      // continuation
                line = String(line.dropLast()) + " " + lines[i].trimmingCharacters(in: .whitespaces)
                i += 1
            }
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { note = ""; continue }
            if t.hasPrefix("#") {
                let body = t.drop(while: { $0 == "#" || $0 == "!" || $0 == "?" })
                    .trimmingCharacters(in: .whitespaces)
                if body.isEmpty || matchBinding(body) != nil { continue }
                if let f = body.first, "-></".contains(f) { continue }   // rulers, markers, shebang
                if t.hasPrefix("#!") || t.hasPrefix("#?") {
                    note = body
                } else {
                    section = body.prefix(1).uppercased() + body.dropFirst()
                    note = ""
                }
                continue
            }
            if t.hasPrefix(".") || t.hasPrefix("::") { continue }   // .load / mode declarations
            guard let m = matchBinding(t) else { continue }
            let (mods, key, cmd) = m
            out.append(SkhdBinding(mods: mods, key: key, command: cmd, section: section, note: note, line: lineNo))
            note = ""
        }
        return out
    }

    private static func matchBinding(_ s: String) -> ([String], String, String)? {
        let ns = s as NSString
        guard let m = bindingRegex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let mods = ns.substring(with: m.range(at: 1)).lowercased()
            .split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        let known: Set<String> = ["alt", "lalt", "ralt", "shift", "lshift", "rshift", "cmd", "lcmd", "rcmd",
                                  "ctrl", "lctrl", "rctrl", "fn", "hyper", "meh"]
        guard mods.allSatisfy(known.contains) else { return nil }
        return (mods, ns.substring(with: m.range(at: 2)).lowercased(),
                ns.substring(with: m.range(at: 3)).trimmingCharacters(in: .whitespaces))
    }

    // MARK: Keys

    private static let hexKeys: [Int: String] = [
        0x00: "a", 0x01: "s", 0x02: "d", 0x03: "f", 0x04: "h", 0x05: "g", 0x06: "z", 0x07: "x",
        0x08: "c", 0x09: "v", 0x0B: "b", 0x0C: "q", 0x0D: "w", 0x0E: "e", 0x0F: "r", 0x10: "y",
        0x11: "t", 0x12: "1", 0x13: "2", 0x14: "3", 0x15: "4", 0x16: "6", 0x17: "5", 0x18: "equal",
        0x19: "9", 0x1A: "7", 0x1B: "minus", 0x1C: "8", 0x1D: "0", 0x1E: "rbracket", 0x1F: "o",
        0x20: "u", 0x21: "lbracket", 0x22: "i", 0x23: "p", 0x24: "return", 0x25: "l", 0x26: "j",
        0x27: "quote", 0x28: "k", 0x29: "semicolon", 0x2A: "backslash", 0x2B: "comma", 0x2C: "slash",
        0x2D: "n", 0x2E: "m", 0x2F: "period", 0x30: "tab", 0x31: "space", 0x32: "grave",
        0x33: "backspace", 0x35: "escape", 0x7B: "left", 0x7C: "right", 0x7D: "down", 0x7E: "up",
    ]

    /// skhd key literal → KeyboardView key id.
    static func keyID(_ literal: String) -> String? {
        let k = literal.lowercased()
        if k.hasPrefix("0x"), let v = Int(k.dropFirst(2), radix: 16) { return hexKeys[v] }
        if k.count == 1, k.first!.isLetter || k.first!.isNumber { return k }
        let names = ["return": "return", "tab": "tab", "space": "space", "backspace": "backspace",
                     "escape": "escape", "left": "left", "right": "right", "up": "up", "down": "down",
                     "delete": "backspace"]
        return names[k]
    }

    static let keySymbols: [String: String] = [
        "comma": ",", "period": ".", "slash": "/", "semicolon": ";", "quote": "'", "lbracket": "[",
        "rbracket": "]", "backslash": "\\", "minus": "-", "equal": "=", "grave": "`", "return": "⏎",
        "tab": "⇥", "space": "␣", "backspace": "⌫", "escape": "⎋", "left": "←", "right": "→",
        "up": "↑", "down": "↓",
    ]

    /// Modifier names → physical modifier key ids on the drawn keyboard.
    static func modifierKeyIDs(_ mods: [String]) -> Set<String> {
        var s = Set<String>()
        for m in mods {
            switch m {
            case "hyper": s.formUnion(["lcmd", "lalt", "lshift", "lctrl"])
            case "meh": s.formUnion(["lalt", "lshift", "lctrl"])
            case "cmd": s.formUnion(["lcmd", "rcmd"])
            case "alt": s.formUnion(["lalt", "ralt"])
            case "shift": s.formUnion(["lshift", "rshift"])
            case "ctrl", "rctrl": s.insert("lctrl")
            default: s.insert(m)        // lcmd, rcmd, lalt, ralt, lshift, rshift, lctrl, fn
            }
        }
        return s
    }

    static func chord(mods: [String], key: String) -> String {
        let sym: [String: String] = ["cmd": "⌘", "lcmd": "L⌘", "rcmd": "R⌘", "alt": "⌥", "lalt": "L⌥",
                                     "ralt": "R⌥", "shift": "⇧", "lshift": "L⇧", "rshift": "R⇧",
                                     "ctrl": "⌃", "lctrl": "L⌃", "rctrl": "R⌃", "fn": "fn",
                                     "hyper": "Hyper", "meh": "Meh"]
        let k = keyID(key).map { keySymbols[$0] ?? $0.uppercased() } ?? key
        return (mods.map { sym[$0] ?? $0 } + [k]).joined(separator: " ")
    }

    // MARK: Human-readable actions

    private static let arrows: [String: String] = [
        "south": "↓", "north": "↑", "west": "←", "east": "→", "prev": "‹", "next": "›",
        "first": "⇤", "last": "⇥", "recent": "↺",
    ]

    private static func firstPart(_ cmd: String) -> String {
        var c = cmd
        if let r = c.range(of: "||") { c = String(c[..<r.lowerBound]) }
        return c.replacingOccurrences(of: "2> /dev/null", with: "").trimmingCharacters(in: .whitespaces)
    }

    static func describe(_ cmd: String) -> String {
        let parts = firstPart(cmd).components(separatedBy: "&&").map { $0.trimmingCharacters(in: .whitespaces) }
        return parts.map(describeOne).joined(separator: ", then ")
    }

    private static func describeOne(_ c: String) -> String {
        let toks = c.split(separator: " ").map(String.init)
        if toks.first == "yabai", toks.count >= 2 {
            if toks[1] == "--start-service" { return "Start yabai" }
            if toks[1] == "--stop-service" { return "Stop yabai" }
            guard toks.count >= 3, toks[1] == "-m" else { return c }
            let domain = toks[2]
            guard let fi = toks.firstIndex(where: { $0.hasPrefix("--") }) else { return c }
            let flag = String(toks[fi].dropFirst(2))
            let arg = fi + 1 < toks.count && !toks[fi + 1].hasPrefix("-") ? toks[fi + 1] : ""
            let a = arg + (arrows[arg].map { " " + $0 } ?? "")
            switch (domain, flag) {
            case (_, "focus"):  return "Focus \(domain) \(a)"
            case ("window", "space"): return "Send window to space \(arg)"
            case (_, "swap"):   return "Swap \(domain) \(a)"
            case (_, "warp"):   return "Warp window \(a)"
            case (_, "resize"): return "Resize window"
            case (_, "rotate"): return "Rotate space \(arg)°"
            case (_, "mirror"): return "Mirror space (\(arg))"
            case (_, "balance"): return "Balance space"
            case (_, "toggle"):
                let rest = toks[fi...].filter { !$0.hasPrefix("--") && !$0.contains(":") }.joined(separator: " ")
                return "Toggle \(rest)"
            default: return "\(flag.capitalized) \(domain) \(arg)".trimmingCharacters(in: .whitespaces)
            }
        }
        if toks.first == "spotify" { return "Spotify \(toks.dropFirst().joined(separator: " "))" }
        if let script = toks.first(where: { $0.contains("/") }) {
            return "Run \((script as NSString).lastPathComponent)"
        }
        return c.count > 60 ? String(c.prefix(57)) + "…" : c
    }

    /// Short symbol drawn on the key cap.
    static func glyph(_ cmd: String) -> String {
        let c = firstPart(cmd)
        let toks = c.split(separator: " ").map(String.init)
        func arg(after flag: String) -> String? {
            guard let i = toks.firstIndex(of: flag), i + 1 < toks.count else { return nil }
            return toks[i + 1]
        }
        if c.contains("--start-service") { return "▶" }
        if c.contains("--stop-service") { return "■" }
        if toks.first == "spotify" { return "♫" }
        if let n = arg(after: "--space"), Int(n) != nil { return "⇢\(n)" }
        if let d = arg(after: "--focus") { return Int(d) != nil ? d : (arrows[d] ?? "•") }
        if let d = arg(after: "--swap") { return "⇄" + (arrows[d] ?? "") }
        if let d = arg(after: "--warp") { return "↪" + (arrows[d] ?? "") }
        if c.contains("--space prev") { return "⇢‹" }
        if c.contains("--space next") { return "⇢›" }
        if c.contains("--resize") { return "↔" }
        if c.contains("--rotate") { return "⟳" }
        if c.contains("--mirror") { return "⇋" }
        if c.contains("zoom") { return "⤢" }
        if c.contains("float") { return "▢" }
        if c.contains("sticky") { return "◎" }
        if c.contains("minimize") { return "▁" }
        if c.contains("--balance") { return "=" }
        if c.contains("screenshot") { return "⌗" }
        if c.contains("sketchybar") { return "▤" }
        if c == ":" { return "∅" }
        return "•"
    }
}
