import AppKit

struct YabaiError: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

/// One window as reported by `yabai -m query --windows`.
/// Parsed with JSONSerialization so key changes across yabai versions don't break decoding.
struct YabaiWindow {
    let id: Int
    let pid: pid_t
    let app: String
    let title: String
    let space: Int
    let display: Int
    let frame: CGRect
    let role: String
    let subrole: String
    let hasFocus: Bool
    let isMinimized: Bool
    let isHidden: Bool
    let isVisible: Bool

    init?(_ d: [String: Any]) {
        guard let id = d["id"] as? Int else { return nil }
        func bool(_ keys: String...) -> Bool {
            for k in keys {
                if let b = d[k] as? Bool { return b }
                if let i = d[k] as? Int { return i != 0 } // yabai < 4 used 0/1
            }
            return false
        }
        self.id = id
        pid = pid_t(d["pid"] as? Int ?? 0)
        app = (d["app"] as? String) ?? ""
        title = (d["title"] as? String) ?? ""
        space = d["space"] as? Int ?? 0
        display = d["display"] as? Int ?? 0
        role = (d["role"] as? String) ?? ""
        subrole = (d["subrole"] as? String) ?? ""
        if let f = d["frame"] as? [String: Any] {
            func n(_ k: String) -> CGFloat { CGFloat((f[k] as? NSNumber)?.doubleValue ?? 0) }
            frame = CGRect(x: n("x"), y: n("y"), width: n("w"), height: n("h"))
        } else {
            frame = .zero
        }
        hasFocus = bool("has-focus", "focused")
        isMinimized = bool("is-minimized", "minimized")
        isHidden = bool("is-hidden", "hidden")
        isVisible = bool("is-visible", "visible")
    }
}

/// Thin wrapper around the yabai CLI. No polling: it only runs when the panel opens or a card is chosen.
final class YabaiClient {
    var path: String?
    /// nil = unknown, learned on first `space --focus` attempt (needs the scripting addition).
    private(set) var canFocusSpaces: Bool?
    private let actionQueue = DispatchQueue(label: "retrospace.yabai", qos: .userInteractive)

    @discardableResult
    private func run(_ args: [String], timeout: TimeInterval = 1.0) -> (status: Int32, out: Data, err: String) {
        guard let path else { return (-1, Data(), "yabai not found") }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { return (-1, Data(), "failed to launch yabai: \(error.localizedDescription)") }
        // Guard against a hung yabai (e.g. during a restart).
        let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        let data = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        killer.cancel()
        return (p.terminationStatus, data, String(decoding: errData, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func queryWindows() -> Result<[YabaiWindow], YabaiError> {
        guard path != nil else {
            return .failure(YabaiError("yabai not found. Set \"yabaiPath\" in ~/.config/retrospace/config.json"))
        }
        let r = run(["-m", "query", "--windows"])
        guard r.status == 0 else {
            return .failure(YabaiError(r.err.isEmpty ? "yabai query failed (is yabai running?)" : r.err))
        }
        guard let arr = try? JSONSerialization.jsonObject(with: r.out) as? [[String: Any]] else {
            return .failure(YabaiError("Unexpected yabai output"))
        }
        return .success(arr.compactMap(YabaiWindow.init))
    }

    func spaceCount() -> Int {
        let r = run(["-m", "query", "--spaces"])
        guard r.status == 0, let arr = try? JSONSerialization.jsonObject(with: r.out) as? [Any] else { return 0 }
        return arr.count
    }

    /// Only used by the Layout tab / arrange hotkey (explicit user action).
    func moveWindow(_ id: Int, toSpace space: Int) -> YabaiError? {
        let r = run(["-m", "window", String(id), "--space", String(space)])
        return r.status == 0 ? nil : YabaiError(r.err.isEmpty ? "move failed" : r.err)
    }

    /// Run work on the serial yabai queue, deliver the result on main.
    func perform<T>(_ work: @escaping (YabaiClient) -> T, completion: @escaping (T) -> Void) {
        actionQueue.async { [self] in
            let v = work(self)
            DispatchQueue.main.async { completion(v) }
        }
    }

    /// Focus a window by id, switching display/Space first when needed. Never moves windows.
    func focus(windowID: Int, completion: @escaping (Result<String, YabaiError>) -> Void) {
        actionQueue.async { [self] in
            let result = focusSync(windowID: windowID)
            DispatchQueue.main.async { completion(result) }
        }
    }

    private func focusSync(windowID: Int) -> Result<String, YabaiError> {
        // 1. Resolve the window's *current* location (it may have moved since the panel opened).
        guard case .success(let windows) = queryWindows() else {
            return .failure(YabaiError("Could not query yabai"))
        }
        guard let w = windows.first(where: { $0.id == windowID }) else {
            return .failure(YabaiError("Window \(windowID) no longer exists"))
        }
        var steps: [String] = []

        if w.isHidden, let app = NSRunningApplication(processIdentifier: w.pid) {
            app.unhide()
            steps.append("unhide")
        }
        if w.isMinimized {
            run(["-m", "window", "--deminimize", String(w.id)])
            steps.append("deminimize")
        }

        // 2. Switch Space if the window isn't on a visible Space. Requires the scripting addition;
        //    without it we fall back to macOS' own "switch to a Space with open windows" behaviour.
        if !w.isVisible && !w.isMinimized && w.space > 0 && canFocusSpaces != false {
            let r = run(["-m", "space", "--focus", String(w.space)])
            if r.status == 0 {
                canFocusSpaces = true
                steps.append("space \(w.space)")
            } else if !r.err.lowercased().contains("already focused") {
                canFocusSpaces = false
                steps.append("space-focus unavailable (\(r.err))")
            }
        }
        if !w.isVisible && canFocusSpaces == false && w.display > 0 {
            if run(["-m", "display", "--focus", String(w.display)]).status == 0 {
                steps.append("display \(w.display)")
            }
        }

        // 3. Focus the window itself.
        let r = run(["-m", "window", "--focus", String(w.id)])
        if r.status != 0 {
            // Last resort: activate the owning app so the user lands close to the target.
            if let app = NSRunningApplication(processIdentifier: w.pid) {
                app.activate(options: [])
                return .success((steps + ["app-activate fallback: \(r.err)"]).joined(separator: " → "))
            }
            return .failure(YabaiError(r.err.isEmpty ? "yabai could not focus window" : r.err))
        }
        steps.append("window \(w.id)")
        return .success(steps.joined(separator: " → "))
    }
}
