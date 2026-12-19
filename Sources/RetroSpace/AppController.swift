import AppKit

final class AppController: NSObject, NSApplicationDelegate {
    /// skhd posts these with /usr/bin/notifyutil -p.
    static let toggleNotification = "com.retrospace.toggle"
    static let arrangeNotification = "com.retrospace.arrange"
    static let keysNotification = "com.retrospace.keys"
    /// Posted by the optional yabai window_focused signal (event-driven MRU tracking).
    static let focusNotification = "com.retrospace.focus"

    private let config = ConfigStore()
    private let yabai = YabaiClient()
    private let icons = IconCache()
    private let memory = MemoryMonitor()
    private lazy var balloon = Balloon()
    private var panel: SwitcherPanel?
    private var isShown = false
    private var mru: [Int] = []
    private let focusFile = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/com.retrospace.focus")

    // Latest data behind list rows (row.id → item)
    private var ports: [String: PortEntry] = [:]
    private var apps: [String: AppMemory] = [:]
    private var moves: [String: LayoutMove] = [:]
    private var pendingConfirm: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        DarwinNotify.observe(Self.toggleNotification) { [weak self] in self?.toggle() }
        DarwinNotify.observe(Self.keysNotification) { [weak self] in self?.toggle(tab: .keys) }
        DarwinNotify.observe(Self.arrangeNotification) { [weak self] in self?.arrangeFromHotkey() }
        DarwinNotify.observe(Self.focusNotification) { [weak self] in self?.readFocusFile() }

        config.reloadIfNeeded()
        yabai.path = config.current.resolvedYabaiPath()
        memory.onAlert = { [weak self] alert in self?.showMemoryAlert(alert) }
        memory.configure(config.current.memory)

        if !CommandLine.arguments.contains("--background") { show() }
    }

    /// `open -a RetroSpace` while running also toggles.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        toggle()
        return false
    }

    func toggle(tab: Tab = .windows) {
        if isShown, let p = panel {
            if tab != .windows && p.tab != tab { p.switchTab(tab) } else { hide(restoreFocus: true) }
            return
        }
        show(tab: tab)
    }

    // MARK: Show / hide

    private func show(tab: Tab = .windows) {
        let t0 = DispatchTime.now().uptimeNanoseconds
        config.reloadIfNeeded()
        let cfg = config.current
        yabai.path = cfg.resolvedYabaiPath()
        memory.configure(cfg.memory)

        let result = yabai.queryWindows()
        let tQuery = DispatchTime.now().uptimeNanoseconds

        var items: [WindowItem] = []
        var error: String?
        var focusedFrame: CGRect?
        switch result {
        case .success(let windows):
            if let f = windows.first(where: { $0.hasFocus }) {
                noteFocus(f.id)
                focusedFrame = f.frame
            }
            items = WindowItem.build(from: windows, config: cfg, mru: mru, ownPID: getpid())
        case .failure(let e):
            error = e.message
        }

        let p = panel ?? makePanel()
        isShown = true
        pendingConfirm = nil
        if NSApp.isHidden { NSApp.unhide(nil) }
        p.present(items: items, selection: WindowItem.defaultSelection(items), config: cfg,
                  icons: icons, error: error, on: screen(for: focusedFrame), tab: tab)
        NSApp.activate(ignoringOtherApps: true)
        p.displayIfNeeded()
        if cfg.sound { Chiptune.play(.open, volume: cfg.soundVolume) }

        Trace.log(String(format: "show total=%.2fms query=%.2fms windows=%d",
                         Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6,
                         Double(tQuery - t0) / 1e6, items.count))
    }

    private func hide(restoreFocus: Bool, sound: Chiptune.Kind = .close) {
        guard isShown, let p = panel else { return }
        isShown = false
        let cfg = config.current
        if cfg.sound { Chiptune.play(sound, volume: cfg.soundVolume) }
        p.orderOut(nil)
        p.clear()
        ports = [:]; apps = [:]; moves = [:]
        if restoreFocus { NSApp.hide(nil) }
    }

    private func makePanel() -> SwitcherPanel {
        let p = SwitcherPanel()
        p.onDismiss = { [weak self] in self?.hide(restoreFocus: true) }
        p.onActivate = { [weak self] item in self?.focus(item) }
        p.requestRows = { [weak self] tab, done in self?.loadRows(tab, done) }
        p.onRowActivate = { [weak self] tab, row in self?.activateRow(tab, row) }
        p.onRowCommand = { [weak self] tab, row, c in self?.rowCommand(tab, row, c) }
        p.onRunBinding = { [weak self] b in self?.run(b) }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: p,
                                               queue: .main) { [weak self] _ in
            self?.hide(restoreFocus: false) // clicked elsewhere / focus lost
        }
        panel = p
        return p
    }

    // MARK: Windows tab

    private func focus(_ item: WindowItem) {
        let t0 = DispatchTime.now().uptimeNanoseconds
        hide(restoreFocus: false, sound: .select)
        noteFocus(item.id)
        yabai.focus(windowID: item.id) { result in
            let ms = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6
            switch result {
            case .success(let steps):
                Trace.log(String(format: "focus %.2fms %@", ms, steps))
            case .failure(let e):
                NSSound.beep()
                NSLog("RetroSpace: %@", e.message)
                Trace.log("focus failed: \(e.message)")
            }
        }
    }

    // MARK: Keys tab

    /// Runs the hotkey's command exactly like skhd would (through your login shell).
    private func run(_ b: SkhdBinding) {
        hide(restoreFocus: false, sound: .select)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh")
        p.arguments = ["-c", b.command]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin")
        p.environment = env
        do { try p.run() } catch { NSSound.beep() }
    }

    // MARK: List tabs: data

    private func loadRows(_ tab: Tab, _ done: @escaping ([ListRow], String) -> Void) {
        let cfg = config.current
        switch tab {
        case .ports:
            DispatchQueue.global(qos: .userInitiated).async {
                let entries = PortScanner.scan()
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.ports = [:]
                    let rows = entries.map { e -> ListRow in
                        let id = "port:\(e.pid):\(e.port)"
                        self.ports[id] = e
                        let place = e.cwd.isEmpty ? "" : "\(e.project)  (\((e.cwd as NSString).abbreviatingWithTildeInPath))"
                        return ListRow(id: id, cells: [":\(e.port)", e.process, place, "pid \(e.pid)"])
                    }
                    done(rows, "\(entries.count) listening port\(entries.count == 1 ? "" : "s")")
                }
            }
        case .memory:
            DispatchQueue.global(qos: .userInitiated).async { [memory] in
                let sys = MemoryProbe.system()
                let list = MemoryProbe.apps()
                let ignored = memory.ignored
                let silenced = memory.silencedUntil
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.apps = [:]
                    var rows: [ListRow] = []
                    for a in list.prefix(40) {
                        let id = "mem:\(a.name)"
                        self.apps[id] = a
                        let limit = memory.threshold(for: a.name)
                        let over = a.bytes > limit
                        let isIgnored = ignored.contains(a.name)
                        let filled = min(10, Int(Double(a.bytes) / Double(max(limit, 1)) * 5))
                        let bar = String(repeating: "█", count: filled) + String(repeating: "░", count: max(0, 10 - filled))
                        let note = isIgnored ? "ignored" : over ? "over \(gb(limit))" : "limit \(gb(limit))"
                        rows.append(ListRow(id: id, cells: [a.name, gb(a.bytes), bar, note],
                                            style: isIgnored ? .dim : over ? .warn : .normal,
                                            icon: self.icon(forAppNamed: a.name)))
                    }
                    var status = sys.summary
                    if let s = silenced {
                        let f = DateFormatter(); f.timeStyle = .short
                        status += " · silenced until \(f.string(from: s))"
                    }
                    done(rows, status)
                }
            }
        case .layout:
            yabai.perform({ y -> ([LayoutMove], [String], Int) in
                guard case .success(let windows) = y.queryWindows() else { return ([], ["yabai query failed"], 0) }
                let count = y.spaceCount()
                let plan = LayoutPlanner.plan(windows: windows, spaceCount: count, rules: cfg.layoutRules, config: cfg)
                return (plan.moves, plan.notes, count)
            }, completion: { [weak self] (planned: ([LayoutMove], [String], Int)) in
                guard let self else { return }
                let (list, notes, count) = planned
                self.moves = [:]
                var rows: [ListRow] = []
                for m in list {
                    let id = "move:\(m.window.id)"
                    self.moves[id] = m
                    let title = WindowItem.shorten(title: m.window.title, app: m.window.app)
                    rows.append(ListRow(id: id,
                                        cells: [cfg.displayName(for: m.window.app), title,
                                                m.inPlace ? "S\(m.target)" : "S\(m.window.space) → S\(m.target)",
                                                m.inPlace ? "✓ in place" : "will move"],
                                        style: m.inPlace ? .dim : .normal,
                                        icon: self.icons.icon(for: m.window.pid)))
                }
                for n in notes { rows.append(ListRow(id: "note", cells: [n], style: .dim)) }
                let pending = list.filter { !$0.inPlace }.count
                done(rows, "\(pending) to move · \(count) spaces · \(cfg.layoutRules.count) rules")
            })
        case .windows, .keys:
            done([], "")
        }
    }

    private func icon(forAppNamed name: String) -> NSImage? {
        let lookup = name == "Docker VM" ? "Docker" : name
        guard let app = NSWorkspace.shared.runningApplications.first(where: {
            $0.localizedName == lookup || $0.bundleURL?.deletingPathExtension().lastPathComponent == lookup
        }) else { return nil }
        return icons.icon(for: app.processIdentifier)
    }

    // MARK: List tabs: actions

    private func activateRow(_ tab: Tab, _ row: ListRow) {
        switch tab {
        case .ports:
            guard let e = ports[row.id], let url = URL(string: "http://localhost:\(e.port)") else { return }
            hide(restoreFocus: false, sound: .select)
            NSWorkspace.shared.open(url)
        case .memory:
            guard let a = apps[row.id] else { return }
            let lookup = a.name == "Docker VM" ? "Docker" : a.name
            if let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == lookup }) {
                hide(restoreFocus: false, sound: .select)
                app.activate(options: [])
            } else {
                panel?.flash("\(a.name) has no window to focus")
            }
        case .layout:
            applyMoves(Array(moves.values))
        case .windows, .keys:
            break
        }
    }

    /// ⌘K quit/kill (press twice), ⌘I ignore, ⌘S silence, ⌘M move one.
    private func rowCommand(_ tab: Tab, _ row: ListRow?, _ c: Character) {
        guard let p = panel else { return }
        switch (tab, c) {
        case (.ports, "k"):
            guard let row, let e = ports[row.id] else { return }
            confirm(row.id, prompt: "Press ⌘K again to kill \(e.process) on :\(e.port)") {
                kill(e.pid, SIGTERM)
                p.flash("Sent SIGTERM to \(e.process) (pid \(e.pid))")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { p.reloadList() }
            }
        case (.memory, "k"):
            guard let row, let a = apps[row.id] else { return }
            confirm(row.id, prompt: "Press ⌘K again to quit \(a.name) (\(gb(a.bytes)))") {
                p.flash(MemoryProbe.quit(a))
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { p.reloadList() }
            }
        case (.memory, "i"):
            guard let row, let a = apps[row.id] else { return }
            let now = memory.toggleIgnore(a.name)
            p.flash(now ? "\(a.name): alerts ignored" : "\(a.name): alerts on")
            p.reloadList()
        case (.memory, "s"):
            if memory.silencedUntil != nil { memory.unsilence(); p.flash("Memory alerts back on") }
            else { memory.silence(hours: 1); p.flash("Memory alerts silenced for 1 hour") }
            p.reloadList()
        case (.layout, "m"):
            guard let row, let m = moves[row.id] else { return }
            applyMoves([m])
        default:
            NSSound.beep()
        }
    }

    private func confirm(_ id: String, prompt: String, action: () -> Void) {
        if pendingConfirm == id {
            pendingConfirm = nil
            action()
        } else {
            pendingConfirm = id
            panel?.flash(prompt, seconds: 4)
        }
    }

    // MARK: Layout

    private func applyMoves(_ list: [LayoutMove]) {
        let todo = list.filter { !$0.inPlace }
        guard !todo.isEmpty else { panel?.flash("Everything is already in place"); return }
        yabai.perform({ y -> [String] in
            todo.compactMap { m in y.moveWindow(m.window.id, toSpace: m.target).map { "\(m.window.app): \($0.message)" } }
        }, completion: { [weak self] (errors: [String]) in
            guard let self else { return }
            let moved = todo.count - errors.count
            let msg = errors.isEmpty ? "Moved \(moved) window\(moved == 1 ? "" : "s")" : "Moved \(moved), failed \(errors.count): \(errors.first ?? "")"
            if self.isShown { self.panel?.flash(msg, seconds: 5); self.panel?.reloadList() }
            else { self.balloon.show(title: "RetroSpace — Layout", message: msg, icon: nil, buttons: [("OK", {})], autoHide: 4) }
            let cfg = self.config.current
            if cfg.sound { Chiptune.play(errors.isEmpty ? .select : .alert, volume: cfg.soundVolume) }
        })
    }

    /// Hotkey (notifyutil -p com.retrospace.arrange): apply the layout directly, no preview.
    private func arrangeFromHotkey() {
        config.reloadIfNeeded()
        let cfg = config.current
        yabai.path = cfg.resolvedYabaiPath()
        yabai.perform({ y -> [LayoutMove] in
            guard case .success(let windows) = y.queryWindows() else { return [] }
            return LayoutPlanner.plan(windows: windows, spaceCount: y.spaceCount(), rules: cfg.layoutRules, config: cfg).moves
        }, completion: { [weak self] (planned: [LayoutMove]) in self?.applyMoves(planned) })
    }

    // MARK: Memory alerts

    private func showMemoryAlert(_ alert: MemoryAlert) {
        let cfg = config.current
        var lines: [String] = []
        if let a = alert.app { lines.append("\(a.name) is using \(gb(a.bytes)) (limit \(gb(alert.threshold))).") }
        lines.append(alert.system.summary)
        if alert.app == nil || !alert.reason.hasSuffix("limit") { lines.insert(alert.reason, at: 0) }
        var buttons: [(String, () -> Void)] = [("Details", { [weak self] in
            guard let self else { return }
            if self.isShown { self.panel?.switchTab(.memory) } else { self.show(tab: .memory) }
        })]
        if let a = alert.app {
            buttons.append(("Ignore \(a.name.count > 12 ? "app" : a.name)", { [weak self] in _ = self?.memory.toggleIgnore(a.name) }))
        }
        buttons.append(("Silence 1h", { [weak self] in self?.memory.silence(hours: 1) }))
        balloon.show(title: "RetroSpace — Memory", message: lines.joined(separator: "\n"),
                     icon: alert.app.flatMap { icon(forAppNamed: $0.name) }, buttons: buttons)
        if cfg.sound { Chiptune.play(.alert, volume: max(cfg.soundVolume, 0.3)) }
    }

    // MARK: MRU + screen

    private func readFocusFile() {
        guard let data = try? Data(contentsOf: focusFile),
              let id = Int(String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
        else { return }
        noteFocus(id)
    }

    private func noteFocus(_ id: Int) {
        if mru.first == id { return }
        mru.removeAll { $0 == id }
        mru.insert(id, at: 0)
        if mru.count > 256 { mru.removeLast(mru.count - 256) }
    }

    /// Display of the focused window (yabai frames are in top-left global coordinates);
    /// falls back to the display under the mouse.
    private func screen(for cgFrame: CGRect?) -> NSScreen {
        let screens = NSScreen.screens
        if let r = cgFrame, r != .zero, let primary = screens.first {
            let center = NSPoint(x: r.midX, y: primary.frame.maxY - r.midY)
            if let s = screens.first(where: { $0.frame.contains(center) }) { return s }
        }
        let mouse = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main ?? screens[0]
    }
}

/// Opt-in timing log used by scripts/measure.sh. Enabled only while the flag file exists.
enum Trace {
    static let dir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/RetroSpace")
    static let flag = dir.appendingPathComponent("trace-enabled")
    static let file = dir.appendingPathComponent("trace.log")

    static func log(_ line: String) {
        guard FileManager.default.fileExists(atPath: flag.path) else { return }
        let stamped = "\(Date().timeIntervalSince1970) \(line)\n"
        if let h = try? FileHandle(forWritingTo: file) {
            h.seekToEndOfFile()
            h.write(Data(stamped.utf8))
            try? h.close()
        } else {
            try? Data(stamped.utf8).write(to: file)
        }
    }
}
