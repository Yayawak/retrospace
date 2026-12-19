import AppKit

/// Win95/98-style palette and bevel drawing. All views using this are flipped (origin top-left).
enum Retro {
    static let silver   = NSColor(srgbRed: 0xC0/255, green: 0xC0/255, blue: 0xC0/255, alpha: 1)
    static let face     = NSColor(srgbRed: 0xD4/255, green: 0xD0/255, blue: 0xC8/255, alpha: 1)
    static let navy     = NSColor(srgbRed: 0, green: 0, blue: 0x80/255, alpha: 1)
    static let light    = NSColor(srgbRed: 0xDF/255, green: 0xDF/255, blue: 0xDF/255, alpha: 1)
    static let shadow   = NSColor(srgbRed: 0x80/255, green: 0x80/255, blue: 0x80/255, alpha: 1)
    static let dark     = NSColor(srgbRed: 0x40/255, green: 0x40/255, blue: 0x40/255, alpha: 1)
    static let white    = NSColor.white
    static let black    = NSColor.black

    static func font(_ size: CGFloat, bold: Bool = false) -> NSFont {
        bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size)
    }

    enum Bevel { case raised, sunken, thinSunken, window }

    static func draw(_ bevel: Bevel, in r: NSRect) {
        switch bevel {
        case .raised:     edge(r, white, black); edge(r.insetBy(dx: 1, dy: 1), light, shadow)
        case .window:     edge(r, light, black); edge(r.insetBy(dx: 1, dy: 1), white, shadow)
        case .sunken:     edge(r, shadow, white); edge(r.insetBy(dx: 1, dy: 1), black, light)
        case .thinSunken: edge(r, shadow, white)
        }
    }

    /// 1-pt frame: top/left in `tl`, bottom/right in `br`.
    private static func edge(_ r: NSRect, _ tl: NSColor, _ br: NSColor) {
        tl.setFill()
        NSRect(x: r.minX, y: r.minY, width: r.width - 1, height: 1).fill()
        NSRect(x: r.minX, y: r.minY, width: 1, height: r.height - 1).fill()
        br.setFill()
        NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
        NSRect(x: r.maxX - 1, y: r.minY, width: 1, height: r.height).fill()
    }

    /// Classic dotted keyboard-focus rectangle.
    static func focusRect(_ r: NSRect, color: NSColor) {
        let p = NSBezierPath(rect: r.insetBy(dx: 0.5, dy: 0.5))
        p.lineWidth = 1
        p.setLineDash([1, 1], count: 2, phase: 0)
        color.setStroke()
        p.stroke()
    }

    static func attrs(_ font: NSFont, _ color: NSColor, align: NSTextAlignment = .left,
                      breakMode: NSLineBreakMode = .byTruncatingTail) -> [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.alignment = align
        p.lineBreakMode = breakMode
        return [.font: font, .foregroundColor: color, .paragraphStyle: p]
    }
}

/// Plain flipped view that paints a background and a bevel.
class BevelView: NSView {
    var fill: NSColor?
    var bevel: Retro.Bevel?
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        if let fill { fill.setFill(); bounds.fill() }
        if let bevel { Retro.draw(bevel, in: bounds) }
    }
}
