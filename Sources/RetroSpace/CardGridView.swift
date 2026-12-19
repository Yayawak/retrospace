import AppKit

/// Draws every card itself in one view: no per-card subviews, cheap to lay out and redraw.
final class CardGridView: NSView {
    var items: [WindowItem] = [] { didSet { needsDisplay = true } }
    var icons: IconCache?
    var columns = 4
    var compact = false
    var onActivate: ((Int) -> Void)?

    let pad: CGFloat = 4
    let gap: CGFloat = 4
    var cardHeight: CGFloat { compact ? 36 : 66 }

    private(set) var selected = -1

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Geometry

    private var cardWidth: CGFloat {
        floor((bounds.width - pad * 2 - gap * CGFloat(columns - 1)) / CGFloat(columns))
    }

    func rows(for count: Int) -> Int { max(1, (count + columns - 1) / columns) }

    func height(forRows rows: Int) -> CGFloat {
        pad * 2 + CGFloat(rows) * cardHeight + CGFloat(max(rows - 1, 0)) * gap
    }

    func rect(for i: Int) -> NSRect {
        let col = i % columns, row = i / columns
        return NSRect(x: pad + CGFloat(col) * (cardWidth + gap),
                      y: pad + CGFloat(row) * (cardHeight + gap),
                      width: cardWidth, height: cardHeight)
    }

    private func index(at p: NSPoint) -> Int? {
        items.indices.first { rect(for: $0).contains(p) }
    }

    // MARK: Selection

    func select(_ i: Int) {
        guard !items.isEmpty else { selected = -1; needsDisplay = true; return }
        let new = min(max(i, 0), items.count - 1)
        if new == selected { return }
        if selected >= 0 && selected < items.count { setNeedsDisplay(rect(for: selected)) }
        selected = new
        setNeedsDisplay(rect(for: new))
        scrollToVisible(rect(for: new).insetBy(dx: 0, dy: -pad))
    }

    func resetSelection(to i: Int) {
        selected = -1
        if i >= 0 { select(i) } else { needsDisplay = true }
    }

    enum Move { case left, right, up, down, next, prev }

    func move(_ m: Move) {
        guard !items.isEmpty else { return }
        let n = items.count, s = max(selected, 0)
        switch m {
        case .left:  select(s - 1 < 0 ? n - 1 : s - 1)
        case .right, .next: select((s + 1) % n)
        case .prev:  select(s - 1 < 0 ? n - 1 : s - 1)
        case .up:    if s - columns >= 0 { select(s - columns) }
        case .down:  select(s + columns < n ? s + columns : (s / columns < rows(for: n) - 1 ? n - 1 : s))
        }
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard let i = index(at: p) else { return }
        select(i)
        onActivate?(i)
    }

    // MARK: Drawing

    private static let numberAttrs   = Retro.attrs(Retro.font(9), Retro.dark)
    private static let numberSel     = Retro.attrs(Retro.font(9), Retro.white)
    private static let spaceAttrs    = Retro.attrs(Retro.font(9), Retro.dark, align: .right)
    private static let spaceSel      = Retro.attrs(Retro.font(9), Retro.white, align: .right)
    private static let nameC         = Retro.attrs(Retro.font(11, bold: true), Retro.black, align: .center)
    private static let nameCSel      = Retro.attrs(Retro.font(11, bold: true), Retro.white, align: .center)
    private static let subC          = Retro.attrs(Retro.font(10), Retro.dark, align: .center, breakMode: .byTruncatingMiddle)
    private static let subCSel       = Retro.attrs(Retro.font(10), Retro.white, align: .center, breakMode: .byTruncatingMiddle)
    private static let nameL         = Retro.attrs(Retro.font(11, bold: true), Retro.black)
    private static let nameLSel      = Retro.attrs(Retro.font(11, bold: true), Retro.white)
    private static let subL          = Retro.attrs(Retro.font(10), Retro.dark, breakMode: .byTruncatingMiddle)
    private static let subLSel       = Retro.attrs(Retro.font(10), Retro.white, breakMode: .byTruncatingMiddle)
    private static let emptyAttrs    = Retro.attrs(Retro.font(11), Retro.dark, align: .center)

    var emptyMessage = "No matching windows"

    override func draw(_ dirtyRect: NSRect) {
        Retro.silver.setFill()
        dirtyRect.fill()
        if items.isEmpty {
            let r = NSRect(x: pad, y: bounds.height / 2 - 8, width: bounds.width - pad * 2, height: 16)
            (emptyMessage as NSString).draw(in: r, withAttributes: Self.emptyAttrs)
            return
        }
        for i in items.indices {
            let r = rect(for: i)
            if r.intersects(dirtyRect) { drawCard(i, in: r) }
        }
    }

    private func drawCard(_ i: Int, in r: NSRect) {
        let item = items[i]
        let sel = i == selected
        (sel ? Retro.navy : Retro.face).setFill()
        r.fill()
        Retro.draw(sel ? .sunken : .raised, in: r)
        if sel { Retro.focusRect(r.insetBy(dx: 3, dy: 3), color: Retro.white) }

        let number = i < 9 ? "\(i + 1)" : ""
        var spaceText = item.spaceLabel
        if item.isFocused { spaceText = "◆ " + spaceText }
        let sub: String = {
            var s = item.subtitle
            if item.isMinimized { s = "[min] " + s }
            if item.isHidden { s = "[hidden] " + s }
            return s
        }()
        let icon = icons?.icon(for: item.pid)
        let inner = r.insetBy(dx: 5, dy: 3)

        if compact {
            (number as NSString).draw(in: NSRect(x: inner.minX, y: inner.minY + 9, width: 10, height: 12),
                                      withAttributes: sel ? Self.numberSel : Self.numberAttrs)
            icon?.draw(in: NSRect(x: inner.minX + 11, y: r.midY - 8, width: 16, height: 16),
                       from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            let textX = inner.minX + 31
            let spaceW: CGFloat = 34
            (spaceText as NSString).draw(in: NSRect(x: inner.maxX - spaceW, y: inner.minY + 1, width: spaceW, height: 12),
                                         withAttributes: sel ? Self.spaceSel : Self.spaceAttrs)
            (item.name as NSString).draw(in: NSRect(x: textX, y: inner.minY, width: inner.maxX - textX - spaceW, height: 14),
                                         withAttributes: sel ? Self.nameLSel : Self.nameL)
            (sub as NSString).draw(in: NSRect(x: textX, y: inner.minY + 15, width: inner.maxX - textX, height: 13),
                                   withAttributes: sel ? Self.subLSel : Self.subL)
        } else {
            (number as NSString).draw(in: NSRect(x: inner.minX, y: inner.minY, width: 14, height: 12),
                                      withAttributes: sel ? Self.numberSel : Self.numberAttrs)
            (spaceText as NSString).draw(in: NSRect(x: inner.maxX - 40, y: inner.minY, width: 40, height: 12),
                                         withAttributes: sel ? Self.spaceSel : Self.spaceAttrs)
            icon?.draw(in: NSRect(x: r.midX - 10, y: inner.minY + 8, width: 20, height: 20),
                       from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            (item.name as NSString).draw(in: NSRect(x: inner.minX, y: inner.minY + 30, width: inner.width, height: 14),
                                         withAttributes: sel ? Self.nameCSel : Self.nameC)
            (sub as NSString).draw(in: NSRect(x: inner.minX, y: inner.minY + 45, width: inner.width, height: 13),
                                   withAttributes: sel ? Self.subCSel : Self.subC)
        }
    }
}
