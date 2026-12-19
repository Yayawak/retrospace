import AppKit

enum Tab: Int, CaseIterable {
    case windows, keys, ports, memory, layout

    var title: String {
        switch self {
        case .windows: return "Windows"
        case .keys: return "Keys"
        case .ports: return "Ports"
        case .memory: return "Memory"
        case .layout: return "Layout"
        }
    }

    var placeholder: String {
        switch self {
        case .windows: return "Find application, title, project or s<N>…"
        case .keys: return "Filter hotkeys: key, action, section…"
        case .ports: return "Filter ports, process or project…"
        case .memory: return "Filter apps…"
        case .layout: return "Filter planned moves…"
        }
    }

    var hints: String {
        switch self {
        case .windows: return "↑↓←→ Move · ⏎ Focus · 1–9 Pick · ⌃⇥ Tabs"
        case .keys:    return "↑↓ Browse · ⏎ Run · ←→ Tabs · Esc Close"
        case .ports:   return "⏎ Open · ⌘K Kill · ⌘R Refresh · ←→ Tabs"
        case .memory:  return "⏎ Focus · ⌘K Quit · ⌘I Ignore · ⌘S Silence 1h"
        case .layout:  return "⏎ Apply all · ⌘M Move one · ⌘R Refresh"
        }
    }

    /// Typed into an empty search field to jump to the tab.
    static func fromPrefix(_ c: String) -> Tab? {
        switch c {
        case "?": return .keys
        case ":": return .ports
        case "!": return .memory
        case "=": return .layout
        default: return nil
        }
    }
}

/// One row in a list tab. `id` lets the controller map the row back to its data.
struct ListRow {
    enum Style { case normal, dim, warn, header }
    var id: String
    var cells: [String]
    var style: Style = .normal
    var icon: NSImage? = nil
    var search: String = ""

    var haystack: String { (search.isEmpty ? cells.joined(separator: " ") : search).lowercased() }

    static func message(_ text: String) -> ListRow {
        ListRow(id: "msg", cells: [text], style: .dim)
    }

    /// Keeps header rows only when a matching row follows them.
    static func filter(_ rows: [ListRow], query: String) -> [ListRow] {
        let tokens = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        if tokens.isEmpty { return rows }
        var out: [ListRow] = []
        var pendingHeader: ListRow?
        for r in rows {
            if r.style == .header { pendingHeader = r; continue }
            if r.id == "msg" || tokens.allSatisfy({ r.haystack.contains($0) }) {
                if let h = pendingHeader { out.append(h); pendingHeader = nil }
                out.append(r)
            }
        }
        return out
    }
}

/// Win98-style white list box, custom drawn rows.
final class ListView: NSView {
    var rows: [ListRow] = [] { didSet { selected = -1; needsDisplay = true } }
    var columns: [CGFloat] = [1]                 // width fractions
    var alignments: [NSTextAlignment] = []
    var onSelectionChange: ((ListRow?) -> Void)?
    var onActivate: ((ListRow) -> Void)?
    let rowHeight: CGFloat = 17
    private(set) var selected = -1

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var selectedRow: ListRow? { rows.indices.contains(selected) ? rows[selected] : nil }
    var contentHeight: CGFloat { CGFloat(rows.count) * rowHeight + 4 }

    private func rect(for i: Int) -> NSRect {
        NSRect(x: 0, y: 2 + CGFloat(i) * rowHeight, width: bounds.width, height: rowHeight)
    }

    private func selectable(_ i: Int) -> Bool {
        rows.indices.contains(i) && rows[i].style != .header && rows[i].id != "msg"
    }

    func select(_ i: Int) {
        guard selectable(i), i != selected else { return }
        if rows.indices.contains(selected) { setNeedsDisplay(rect(for: selected)) }
        selected = i
        setNeedsDisplay(rect(for: i))
        scrollToVisible(rect(for: i).insetBy(dx: 0, dy: -rowHeight))
        onSelectionChange?(rows[i])
    }

    func selectFirst() {
        if let i = rows.indices.first(where: selectable) { select(i) } else { onSelectionChange?(nil) }
    }

    func move(_ delta: Int) {
        guard !rows.isEmpty else { return }
        var i = selected < 0 ? (delta > 0 ? -1 : rows.count) : selected
        repeat { i += delta } while rows.indices.contains(i) && !selectable(i)
        if selectable(i) { select(i) }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let i = Int((p.y - 2) / rowHeight)
        guard selectable(i) else { return }
        select(i)
        if event.clickCount >= 2 { onActivate?(rows[i]) }
    }

    private static let font = Retro.font(11)
    private static let bold = Retro.font(11, bold: true)

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        dirtyRect.fill()
        let total = columns.reduce(0, +)
        for i in rows.indices {
            let r = rect(for: i)
            guard r.intersects(dirtyRect) else { continue }
            let row = rows[i]
            let sel = i == selected
            var color: NSColor = .black
            var font = Self.font
            switch row.style {
            case .header:
                Retro.face.setFill(); r.fill()
                Retro.shadow.setFill(); NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
                font = Self.bold
            case .dim: color = Retro.shadow
            case .warn: color = NSColor(srgbRed: 0.55, green: 0, blue: 0, alpha: 1); font = Self.bold
            case .normal: break
            }
            if sel {
                Retro.navy.setFill(); r.fill()
                color = .white
                Retro.focusRect(r.insetBy(dx: 1, dy: 1), color: .white)
            }
            var x: CGFloat = 4
            if let icon = row.icon {
                icon.draw(in: NSRect(x: x, y: r.minY + 1.5, width: 14, height: 14), from: .zero,
                          operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                x += 18
            }
            let usable = bounds.width - x - 4
            for (c, text) in row.cells.enumerated() {
                let frac = row.cells.count == 1 ? total : (c < columns.count ? columns[c] : 0)
                let w = floor(usable * frac / max(total, 0.0001))
                let align = c < alignments.count ? alignments[c] : .left
                let attrs = Retro.attrs(font, color, align: align, breakMode: .byTruncatingTail)
                (text as NSString).draw(in: NSRect(x: x, y: r.minY + 2, width: w - 4, height: rowHeight - 3),
                                        withAttributes: attrs)
                x += w
            }
        }
    }
}

/// Classic Win98 property-sheet tabs.
final class TabStripView: NSView {
    var selected: Tab = .windows { didSet { needsDisplay = true } }
    var onSelect: ((Tab) -> Void)?
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private static let attrs = Retro.attrs(Retro.font(11), .black, align: .center)
    private static let boldAttrs = Retro.attrs(Retro.font(11, bold: true), .black, align: .center)
    private let tabWidth: CGFloat = 74

    private func rect(for t: Tab) -> NSRect {
        let x = 2 + CGFloat(t.rawValue) * tabWidth
        return t == selected ? NSRect(x: x - 2, y: 0, width: tabWidth + 4, height: bounds.height + 1)
                             : NSRect(x: x, y: 3, width: tabWidth, height: bounds.height - 3)
    }

    override func draw(_ dirtyRect: NSRect) {
        Retro.silver.setFill(); bounds.fill()
        // baseline of the sheet
        NSColor.white.setFill(); NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
        for t in Tab.allCases where t != selected { drawTab(t) }
        drawTab(selected)
    }

    private func drawTab(_ t: Tab) {
        let r = rect(for: t)
        Retro.silver.setFill(); r.fill()
        NSColor.white.setFill()
        NSRect(x: r.minX, y: r.minY + 2, width: 1, height: r.height - 2).fill()
        NSRect(x: r.minX + 2, y: r.minY, width: r.width - 4, height: 1).fill()
        NSRect(x: r.minX + 1, y: r.minY + 1, width: 1, height: 1).fill()
        NSColor.black.setFill()
        NSRect(x: r.maxX - 1, y: r.minY + 2, width: 1, height: r.height - 2).fill()
        Retro.shadow.setFill()
        NSRect(x: r.maxX - 2, y: r.minY + 1, width: 1, height: r.height - 1).fill()
        let label = "\(t.rawValue + 1) \(t.title)"
        (label as NSString).draw(in: NSRect(x: r.minX, y: r.minY + 3, width: r.width, height: 14),
                                 withAttributes: t == selected ? Self.boldAttrs : Self.attrs)
        if t == selected {
            Retro.focusRect(NSRect(x: r.minX + 6, y: r.minY + 3, width: r.width - 12, height: 14), color: .black)
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let t = Tab.allCases.first(where: { rect(for: $0).contains(p) }) { onSelect?(t) }
    }
}
