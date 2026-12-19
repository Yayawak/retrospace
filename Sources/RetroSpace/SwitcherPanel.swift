import AppKit

/// Borderless floating panel with Win98 tabs: Windows · Keys · Ports · Memory · Layout.
final class SwitcherPanel: NSPanel, NSTextFieldDelegate {
    // Windows tab
    var onActivate: ((WindowItem) -> Void)?
    var onDismiss: (() -> Void)?
    // List tabs (Ports / Memory / Layout): controller supplies rows asynchronously.
    var requestRows: ((Tab, @escaping ([ListRow], String) -> Void) -> Void)?
    var onRowActivate: ((Tab, ListRow) -> Void)?
    var onRowCommand: ((Tab, ListRow?, Character) -> Void)?
    // Keys tab
    var onRunBinding: ((SkhdBinding) -> Void)?
    var skhdrcOverride: String?

    private(set) var tab: Tab = .windows

    private let root = BevelView()
    private let titleBar = TitleBarView()
    private let searchWell = BevelView()
    private let search = NSTextField()
    private let tabStrip = TabStripView()
    private let contentWell = BevelView()
    private let gridScroll = NSScrollView()
    private let grid = CardGridView()
    private let listScroll = NSScrollView()
    private let list = ListView()
    private let keysPane = KeysPane(frame: .zero)
    private let statusLeft = BevelView()
    private let statusRight = BevelView()
    private let statusLeftLabel = NSTextField(labelWithString: "")
    private let statusRightLabel = NSTextField(labelWithString: "")

    private var allItems: [WindowItem] = []
    private var windowsError: String?
    private var gridHeight: CGFloat = 0
    private var listRowsRaw: [ListRow] = []
    private var flashWork: DispatchWorkItem?
    private let listContentHeight: CGFloat = 330

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: 300),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        hasShadow = true
        isOpaque = true
        backgroundColor = Retro.silver
        animationBehavior = .none
        title = "RetroSpace"
        buildViews()
    }

    private func buildViews() {
        root.fill = Retro.silver
        root.bevel = .window
        contentView = root

        titleBar.onClose = { [weak self] in self?.onDismiss?() }
        searchWell.fill = .white
        searchWell.bevel = .sunken
        search.isBordered = false
        search.drawsBackground = false
        search.focusRingType = .none
        search.font = Retro.font(11)
        search.textColor = .black
        search.cell?.isScrollable = true
        search.cell?.wraps = false
        search.delegate = self
        searchWell.addSubview(search)

        tabStrip.onSelect = { [weak self] t in self?.switchTab(t) }

        contentWell.fill = Retro.silver
        contentWell.bevel = .sunken
        for s in [gridScroll, listScroll] {
            s.drawsBackground = false
            s.hasVerticalScroller = true
            s.autohidesScrollers = true
            s.scrollerStyle = .overlay
            s.borderType = .noBorder
        }
        gridScroll.documentView = grid
        listScroll.documentView = list
        grid.onActivate = { [weak self] i in self?.activateCard(i) }
        list.onActivate = { [weak self] row in self?.activateRow(row) }
        keysPane.list.onActivate = { [weak self] row in self?.activateRow(row) }
        for v in [gridScroll, listScroll, keysPane] as [NSView] { contentWell.addSubview(v) }

        for (well, label) in [(statusLeft, statusLeftLabel), (statusRight, statusRightLabel)] {
            well.fill = Retro.silver
            well.bevel = .thinSunken
            label.font = Retro.font(10)
            label.textColor = .black
            label.lineBreakMode = .byTruncatingTail
            well.addSubview(label)
        }
        statusRightLabel.alignment = .right

        for v in [titleBar, searchWell, tabStrip, contentWell, statusLeft, statusRight] as [NSView] { root.addSubview(v) }
    }

    // MARK: Presenting

    func present(items: [WindowItem], selection: Int, config: Config, icons: IconCache,
                 error: String?, on screen: NSScreen, tab startTab: Tab) {
        allItems = items
        windowsError = error
        skhdrcOverride = config.skhdrc
        grid.icons = icons
        grid.columns = config.columns
        grid.compact = config.compact
        grid.emptyMessage = error ?? "No windows found"
        search.stringValue = ""

        let rows = min(grid.rows(for: items.count), config.maxVisibleRows)
        gridHeight = grid.height(forRows: rows)
        let width = CGFloat(config.panelWidth)
        let height = panelHeight(for: startTab)
        let vf = screen.visibleFrame
        let origin = NSPoint(x: round(vf.midX - width / 2), y: round(vf.midY - height / 2 + vf.height * 0.08))
        setFrame(NSRect(origin: origin, size: NSSize(width: width, height: height)), display: false)

        grid.items = items
        tab = .windows
        switchTab(startTab, force: true)
        if startTab == .windows { grid.resetSelection(to: selection) }

        makeKeyAndOrderFront(nil)
        makeFirstResponder(search)
    }

    func clear() {
        allItems = []
        grid.items = []
        list.rows = []
        listRowsRaw = []
        search.stringValue = ""
    }

    private func contentHeight(for t: Tab) -> CGFloat {
        t == .windows ? gridHeight : listContentHeight
    }

    private func panelHeight(for t: Tab) -> CGFloat {
        // title 18 · search 22 · tabs 20 · content · status 18, plus gaps/borders
        3 + 18 + 4 + 22 + 4 + 20 + (contentHeight(for: t) + 4) + 3 + 18 + 3
    }

    private func layoutViews() {
        let w = frame.width, h = frame.height
        root.frame = NSRect(x: 0, y: 0, width: w, height: h)
        var y: CGFloat = 3
        titleBar.frame = NSRect(x: 3, y: y, width: w - 6, height: 18); y += 18 + 4
        searchWell.frame = NSRect(x: 4, y: y, width: w - 8, height: 22); y += 22 + 4
        search.frame = NSRect(x: 5, y: 3, width: searchWell.frame.width - 10, height: 16)
        tabStrip.frame = NSRect(x: 4, y: y, width: w - 8, height: 20); y += 20
        contentWell.frame = NSRect(x: 4, y: y, width: w - 8, height: contentHeight(for: tab) + 4)
        let inner = contentWell.bounds.insetBy(dx: 2, dy: 2)
        gridScroll.frame = inner
        listScroll.frame = inner
        keysPane.frame = inner
        let statusY = h - 3 - 18
        let leftW = floor((w - 8) * 0.42)
        statusLeft.frame = NSRect(x: 4, y: statusY, width: leftW, height: 18)
        statusRight.frame = NSRect(x: 4 + leftW + 2, y: statusY, width: w - 8 - leftW - 2, height: 18)
        statusLeftLabel.frame = statusLeft.bounds.insetBy(dx: 4, dy: 2)
        statusRightLabel.frame = statusRight.bounds.insetBy(dx: 4, dy: 2)
        root.needsDisplay = true
    }

    // MARK: Tabs

    func switchTab(_ t: Tab, force: Bool = false) {
        guard force || t != tab else { return }
        tab = t
        tabStrip.selected = t
        search.stringValue = ""
        search.placeholderAttributedString = NSAttributedString(
            string: t.placeholder, attributes: [.font: Retro.font(11), .foregroundColor: Retro.shadow])

        // Resize keeping the top edge fixed.
        var f = frame
        let newH = panelHeight(for: t)
        f.origin.y += f.height - newH
        f.size.height = newH
        setFrame(f, display: false)
        layoutViews()

        gridScroll.isHidden = t != .windows
        listScroll.isHidden = !(t == .ports || t == .memory || t == .layout)
        keysPane.isHidden = t != .keys
        statusRightLabel.stringValue = t.hints

        switch t {
        case .windows:
            updateGridDocument()
            grid.resetSelection(to: WindowItem.defaultSelection(grid.items))
            grid.scroll(.zero)
            updateWindowsStatus()
        case .keys:
            statusLeftLabel.stringValue = keysPane.reload(skhdrcOverride: skhdrcOverride)
            keysPane.needsLayout = true
            keysPane.layoutSubtreeIfNeeded()
            keysPane.applyFilter("")
        case .ports, .memory, .layout:
            configureListColumns(for: t)
            reloadList()
        }
        displayIfNeeded()
    }

    private func configureListColumns(for t: Tab) {
        switch t {
        case .ports:  list.columns = [0.14, 0.20, 0.46, 0.20]; list.alignments = [.left, .left, .left, .right]
        case .memory: list.columns = [0.34, 0.16, 0.30, 0.20]; list.alignments = [.left, .right, .left, .left]
        case .layout: list.columns = [0.22, 0.36, 0.20, 0.22]; list.alignments = [.left, .left, .center, .left]
        default:      list.columns = [1]
        }
    }

    /// Ask the controller for fresh rows (shows "Loading…" meanwhile).
    func reloadList() {
        let t = tab
        listRowsRaw = [.message("Loading…")]
        applyListFilter(keepSelectionID: nil)
        requestRows?(t) { [weak self] rows, status in
            guard let self, self.tab == t, self.isVisible else { return }
            let keep = self.list.selectedRow?.id
            self.listRowsRaw = rows.isEmpty ? [.message("Nothing here")] : rows
            self.statusLeftLabel.stringValue = status
            self.applyListFilter(keepSelectionID: keep)
        }
    }

    private func applyListFilter(keepSelectionID: String?) {
        list.rows = ListRow.filter(listRowsRaw, query: search.stringValue)
        list.frame = NSRect(x: 0, y: 0, width: listScroll.contentSize.width,
                            height: max(list.contentHeight, listScroll.contentSize.height))
        if let id = keepSelectionID, let i = list.rows.firstIndex(where: { $0.id == id }) {
            list.select(i)
        } else {
            list.scroll(.zero)
            list.selectFirst()
        }
    }

    /// Temporary message in the right status pane (e.g. "Press ⌘K again to confirm").
    func flash(_ message: String, seconds: TimeInterval = 3) {
        statusRightLabel.stringValue = message
        flashWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.statusRightLabel.stringValue = self.tab.hints
        }
        flashWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: w)
    }

    // MARK: Windows grid

    private func updateGridDocument() {
        let width = gridScroll.contentSize.width
        let h = max(grid.height(forRows: grid.rows(for: grid.items.count)), gridScroll.contentSize.height)
        grid.frame = NSRect(x: 0, y: 0, width: width, height: h)
    }

    private func updateWindowsStatus() {
        if windowsError != nil {
            statusLeftLabel.stringValue = "yabai error"
        } else if grid.items.count == allItems.count {
            statusLeftLabel.stringValue = "\(allItems.count) window\(allItems.count == 1 ? "" : "s")"
        } else {
            statusLeftLabel.stringValue = "\(grid.items.count) of \(allItems.count) windows"
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        switch tab {
        case .windows:
            let tokens = WindowItem.tokens(search.stringValue)
            let filtered = tokens.isEmpty ? allItems : allItems.filter { $0.matches(tokens) }
            grid.items = filtered
            updateGridDocument()
            grid.resetSelection(to: tokens.isEmpty ? WindowItem.defaultSelection(filtered) : (filtered.isEmpty ? -1 : 0))
            grid.scroll(.zero)
            updateWindowsStatus()
        case .keys:
            keysPane.applyFilter(search.stringValue)
        case .ports, .memory, .layout:
            applyListFilter(keepSelectionID: nil)
        }
    }

    // MARK: Keyboard (handled before the field editor sees it)

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, handleKey(event) { return }
        super.sendEvent(event)
    }

    private static let digitKeyCodes: [UInt16: Int] = [18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9]

    private func handleKey(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .control, .option, .shift])
        let chars = e.charactersIgnoringModifiers ?? ""
        let searchEmpty = search.stringValue.isEmpty

        // Global keys
        if e.keyCode == 53 { onDismiss?(); return true }
        if e.keyCode == 48 && mods.contains(.control) {                      // ⌃⇥ / ⌃⇧⇥
            cycleTab(mods.contains(.shift) ? -1 : 1); return true
        }
        if mods == .option, let d = Self.digitKeyCodes[e.keyCode], let t = Tab(rawValue: d - 1) {
            switchTab(t); return true                                        // ⌥1 … ⌥5
        }
        if searchEmpty, mods.subtracting(.shift).isEmpty, let t = Tab.fromPrefix(e.characters ?? "") {
            switchTab(t); return true                                        // ? : ! =
        }
        if mods == .command && chars == "w" { onDismiss?(); return true }

        if tab == .windows { return handleWindowsKey(e, mods: mods, chars: chars, searchEmpty: searchEmpty) }

        // List-style tabs
        let activeList = tab == .keys ? keysPane.list : list
        switch e.keyCode {
        case 36, 76:
            if let row = activeList.selectedRow { activateRow(row) } else { NSSound.beep() }
            return true
        case 125: activeList.move(1); return true
        case 126: activeList.move(-1); return true
        case 123: cycleTab(-1); return true
        case 124: cycleTab(1); return true
        case 48: activeList.move(mods.contains(.shift) ? -1 : 1); return true
        case 116: activeList.move(-8); return true                           // page up
        case 121: activeList.move(8); return true                            // page down
        default: break
        }
        if mods == .control {
            if chars == "n" { activeList.move(1); return true }
            if chars == "p" { activeList.move(-1); return true }
        }
        if mods == .command, let c = chars.first, "kimsr".contains(c), tab != .keys {
            if c == "r" { reloadList(); return true }
            onRowCommand?(tab, list.selectedRow, c)
            return true
        }
        return false
    }

    private func handleWindowsKey(_ e: NSEvent, mods: NSEvent.ModifierFlags, chars: String, searchEmpty: Bool) -> Bool {
        switch e.keyCode {
        case 36, 76: activateCard(grid.selected); return true
        case 48: grid.move(mods.contains(.shift) ? .prev : .next); return true
        case 123: grid.move(.left); return true
        case 124: grid.move(.right); return true
        case 125: grid.move(.down); return true
        case 126: grid.move(.up); return true
        default: break
        }
        if mods == .control {
            if chars == "n" { grid.move(.down); return true }
            if chars == "p" { grid.move(.up); return true }
        }
        // 1–9 pick a card when the search field is empty; ⌘1–⌘9 always pick.
        if let d = Int(chars), (1...9).contains(d), mods == .command || (mods.isEmpty && searchEmpty) {
            if d <= grid.items.count { activateCard(d - 1) } else { NSSound.beep() }
            return true
        }
        return false
    }

    private func cycleTab(_ delta: Int) {
        let n = Tab.allCases.count
        switchTab(Tab(rawValue: (tab.rawValue + delta + n) % n) ?? .windows)
    }

    private func activateCard(_ index: Int) {
        guard index >= 0, index < grid.items.count else { NSSound.beep(); return }
        onActivate?(grid.items[index])
    }

    private func activateRow(_ row: ListRow) {
        if tab == .keys {
            if let b = keysPane.binding(for: row) { onRunBinding?(b) }
            return
        }
        onRowActivate?(tab, row)
    }
}

/// Navy title bar with a classic close box.
final class TitleBarView: NSView {
    var onClose: (() -> Void)?
    override var isFlipped: Bool { true }
    private static let titleAttrs = Retro.attrs(Retro.font(11, bold: true), .white)
    private var closeRect: NSRect { NSRect(x: bounds.maxX - 18, y: 2, width: 16, height: 14) }

    override func draw(_ dirtyRect: NSRect) {
        Retro.navy.setFill()
        bounds.fill()
        NSColor.white.setFill()
        for (dx, dy) in [(0, 0), (5, 0), (0, 5), (5, 5)] {
            NSRect(x: 5 + CGFloat(dx), y: 4 + CGFloat(dy), width: 4, height: 4).fill()
        }
        ("RetroSpace — Switch Window" as NSString)
            .draw(in: NSRect(x: 19, y: 2, width: bounds.width - 42, height: 14), withAttributes: Self.titleAttrs)
        let c = closeRect
        Retro.face.setFill(); c.fill()
        Retro.draw(.raised, in: c)
        let x = NSBezierPath()
        x.lineWidth = 1.5
        x.move(to: NSPoint(x: c.minX + 5, y: c.minY + 4)); x.line(to: NSPoint(x: c.maxX - 5, y: c.maxY - 4))
        x.move(to: NSPoint(x: c.maxX - 5, y: c.minY + 4)); x.line(to: NSPoint(x: c.minX + 5, y: c.maxY - 4))
        NSColor.black.setStroke(); x.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        if closeRect.contains(convert(event.locationInWindow, from: nil)) { onClose?() }
    }
}
