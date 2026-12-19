import AppKit

/// ANSI Mac keyboard drawn Win98-style. Shows every binding that shares the selected
/// binding's modifier group, with a glyph for what each key does.
final class KeyboardView: NSView {
    struct Cap { let id: String; let label: String; let x: CGFloat; let w: CGFloat; let row: Int; let half: Int }

    static let caps: [Cap] = {
        var caps: [Cap] = []
        func row(_ r: Int, _ items: [(String, String, CGFloat)]) {
            var x: CGFloat = 0
            for (id, label, w) in items { caps.append(Cap(id: id, label: label, x: x, w: w, row: r, half: 0)); x += w }
        }
        func keys(_ s: String) -> [(String, String, CGFloat)] { s.map { (String($0), String($0).uppercased(), CGFloat(1)) } }
        row(0, [("grave", "`", 1)] + keys("1234567890") + [("minus", "-", 1), ("equal", "=", 1), ("backspace", "⌫", 2)])
        row(1, [("tab", "⇥", 1.5)] + keys("qwertyuiop") + [("lbracket", "[", 1), ("rbracket", "]", 1), ("backslash", "\\", 1.5)])
        row(2, [("caps", "⇪", 1.75)] + keys("asdfghjkl") + [("semicolon", ";", 1), ("quote", "'", 1), ("return", "⏎", 2.25)])
        row(3, [("lshift", "⇧", 2.25)] + keys("zxcvbnm") + [("comma", ",", 1), ("period", ".", 1), ("slash", "/", 1), ("rshift", "⇧", 2.75)])
        row(4, [("fn", "fn", 1), ("lctrl", "⌃", 1), ("lalt", "⌥", 1), ("lcmd", "⌘", 1.25), ("space", "", 5.5),
                ("rcmd", "⌘", 1.25), ("ralt", "⌥", 1), ("left", "←", 1)])
        caps.append(Cap(id: "up", label: "↑", x: 13, w: 1, row: 4, half: 1))
        caps.append(Cap(id: "down", label: "↓", x: 13, w: 1, row: 4, half: 2))
        caps.append(Cap(id: "right", label: "→", x: 14, w: 1, row: 4, half: 0))
        return caps
    }()

    var glyphs: [String: String] = [:] { didSet { needsDisplay = true } }
    var litModifiers: Set<String> = [] { didSet { needsDisplay = true } }
    var selectedKey: String? { didSet { needsDisplay = true } }
    var caption = "" { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }
    static let keyHeight: CGFloat = 23
    static let preferredHeight: CGFloat = 5 * (keyHeight + 3) + 20

    private static let labelAttrs = Retro.attrs(Retro.font(8), Retro.dark)
    private static let labelSel = Retro.attrs(Retro.font(8), .white)
    private static let glyphAttrs = Retro.attrs(Retro.font(10, bold: true), Retro.navy, align: .center)
    private static let glyphSel = Retro.attrs(Retro.font(10, bold: true), .white, align: .center)
    private static let modAttrs = Retro.attrs(Retro.font(10, bold: true), .white, align: .center)
    private static let captionAttrs = Retro.attrs(Retro.font(10), .black, breakMode: .byTruncatingTail)
    private static let tipYellow = NSColor(srgbRed: 1, green: 1, blue: 0xE1 / 255, alpha: 1)

    override func draw(_ dirtyRect: NSRect) {
        Retro.silver.setFill(); bounds.fill()
        let unit = floor((bounds.width - 4) / 15)
        let h = Self.keyHeight
        for cap in Self.caps {
            var r = NSRect(x: 2 + cap.x * unit, y: 2 + CGFloat(cap.row) * (h + 3), width: cap.w * unit - 2, height: h)
            if cap.half == 1 { r.size.height = h / 2 - 1 }
            if cap.half == 2 { r.origin.y += h / 2; r.size.height = h / 2 }
            let isSel = cap.id == selectedKey
            let isMod = litModifiers.contains(cap.id)
            let glyph = glyphs[cap.id]
            (isSel ? Retro.navy : isMod ? Retro.shadow : glyph != nil ? Self.tipYellow : Retro.face).setFill()
            r.fill()
            Retro.draw(isSel || isMod ? .sunken : .raised, in: r)
            if cap.half != 0 {
                (cap.label as NSString).draw(in: r.insetBy(dx: 1, dy: -1),
                                             withAttributes: isSel ? Self.glyphSel : Self.labelAttrs)
                continue
            }
            if isMod {
                (cap.label as NSString).draw(in: NSRect(x: r.minX, y: r.minY + 4, width: r.width, height: 14),
                                             withAttributes: Self.modAttrs)
                continue
            }
            (cap.label as NSString).draw(in: NSRect(x: r.minX + 3, y: r.minY + 1, width: r.width - 4, height: 10),
                                         withAttributes: isSel ? Self.labelSel : Self.labelAttrs)
            if let g = glyph {
                (g as NSString).draw(in: NSRect(x: r.minX + 1, y: r.minY + 8, width: r.width - 2, height: 14),
                                     withAttributes: isSel ? Self.glyphSel : Self.glyphAttrs)
            }
        }
        let cy = 2 + 5 * (h + 3)
        (caption as NSString).draw(in: NSRect(x: 4, y: cy, width: bounds.width - 8, height: 16),
                                   withAttributes: Self.captionAttrs)
    }

    func show(_ selected: SkhdBinding?, among all: [SkhdBinding]) {
        guard let b = selected else {
            glyphs = [:]; litModifiers = []; selectedKey = nil
            caption = "Select a hotkey to see its modifier group on the keyboard"
            return
        }
        let group = all.filter { $0.modGroup == b.modGroup }
        var g: [String: String] = [:]
        for x in group { if let id = x.keyID, g[id] == nil { g[id] = x.glyph } }
        glyphs = g
        litModifiers = Skhd.modifierKeyIDs(b.mods)
        selectedKey = b.keyID
        caption = "\(b.chord)  →  \(b.description)   ·   \(group.count) keys share \(b.mods.joined(separator: " + "))"
    }
}

/// Keyboard on top, filtered hotkey list below.
final class KeysPane: NSView {
    let keyboard = KeyboardView()
    let scroll = NSScrollView()
    let list = ListView()
    private(set) var bindings: [SkhdBinding] = []
    private var allRows: [ListRow] = []
    private var path: String?

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        list.columns = [0.30, 0.70]
        scroll.documentView = list
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        addSubview(keyboard)
        addSubview(scroll)
        list.onSelectionChange = { [weak self] row in
            guard let self else { return }
            self.keyboard.show(row.flatMap { self.binding(for: $0) }, among: self.bindings)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        keyboard.frame = NSRect(x: 0, y: 0, width: bounds.width, height: KeyboardView.preferredHeight)
        scroll.frame = NSRect(x: 0, y: KeyboardView.preferredHeight, width: bounds.width,
                              height: bounds.height - KeyboardView.preferredHeight)
        resizeList()
    }

    private func resizeList() {
        list.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width,
                            height: max(list.contentHeight, scroll.contentSize.height))
    }

    func binding(for row: ListRow) -> SkhdBinding? {
        guard row.id.hasPrefix("key:"), let i = Int(row.id.dropFirst(4)), bindings.indices.contains(i) else { return nil }
        return bindings[i]
    }

    /// Re-reads skhdrc (cheap: one small text file) every time the tab opens.
    func reload(skhdrcOverride: String?) -> String {
        path = Skhd.configPath(override: skhdrcOverride)
        guard let path, let text = try? String(contentsOfFile: path, encoding: .utf8) else {
            bindings = []
            allRows = [.message("skhdrc not found (set \"skhdrc\" in config.json)")]
            return "no skhdrc"
        }
        bindings = Skhd.parse(text)
        // Sections that contain navigation (focus) bindings come first: they matter most.
        var order: [String] = []
        for b in bindings where !order.contains(b.section) { order.append(b.section) }
        let navSections = Set(bindings.filter(\.isNavigation).map(\.section))
        order = order.filter(navSections.contains) + order.filter { !navSections.contains($0) }

        var rows: [ListRow] = []
        for s in order {
            let star = navSections.contains(s) ? "★ " : ""
            rows.append(ListRow(id: "h:\(s)", cells: [star + s], style: .header))
            for (i, b) in bindings.enumerated() where b.section == s {
                let desc = b.note.isEmpty ? b.description : "\(b.description) — \(b.note)"
                rows.append(ListRow(id: "key:\(i)", cells: [b.chord, desc],
                                    search: "\(b.chord) \(b.mods.joined(separator: " ")) \(b.key) \(desc) \(b.command) \(s)"))
            }
        }
        allRows = rows
        return "\(bindings.count) hotkeys · \((path as NSString).abbreviatingWithTildeInPath)"
    }

    func applyFilter(_ query: String) {
        list.rows = ListRow.filter(allRows, query: query)
        resizeList()
        list.scroll(.zero)
        list.selectFirst()
    }
}
