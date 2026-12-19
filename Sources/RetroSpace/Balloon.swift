import AppKit

/// Win98 push button, custom drawn.
final class RetroButton: NSView {
    var title: String { didSet { needsDisplay = true } }
    var action: (() -> Void)?
    private var pressed = false { didSet { needsDisplay = true } }
    private static let attrs = Retro.attrs(Retro.font(11), .black, align: .center)

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        Retro.face.setFill(); bounds.fill()
        Retro.draw(pressed ? .sunken : .raised, in: bounds)
        let off: CGFloat = pressed ? 1 : 0
        (title as NSString).draw(in: NSRect(x: off, y: 4 + off, width: bounds.width, height: 14), withAttributes: Self.attrs)
    }

    override func mouseDown(with event: NSEvent) { pressed = true }
    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        pressed = false
        if inside { action?() }
    }

    static func width(for title: String) -> CGFloat {
        ceil((title as NSString).size(withAttributes: attrs).width) + 18
    }
}

/// Small non-activating "balloon" in the bottom-right corner. Never steals keyboard focus.
final class Balloon: NSPanel {
    private let root = BevelView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let body = NSTextField(wrappingLabelWithString: "")
    private let iconView = NSImageView()
    private var buttons: [RetroButton] = []
    private var dismissWork: DispatchWorkItem?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 320, height: 120),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        hasShadow = true
        animationBehavior = .none
        backgroundColor = Retro.silver
        root.fill = Retro.silver
        root.bevel = .window
        contentView = root
        titleLabel.font = Retro.font(11, bold: true)
        titleLabel.textColor = .white
        titleLabel.drawsBackground = true
        titleLabel.backgroundColor = Retro.navy
        body.font = Retro.font(11)
        body.textColor = .black
        body.maximumNumberOfLines = 4
        iconView.imageScaling = .scaleProportionallyUpOrDown
        for v in [titleLabel, body, iconView] as [NSView] { root.addSubview(v) }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(title: String, message: String, icon: NSImage?, buttons specs: [(String, () -> Void)], autoHide: TimeInterval = 15) {
        buttons.forEach { $0.removeFromSuperview() }
        buttons = specs.map { spec in
            RetroButton(spec.0) { [weak self] in self?.dismiss(); spec.1() }
        }
        buttons.forEach { root.addSubview($0) }

        let w: CGFloat = 340, h: CGFloat = 128
        titleLabel.stringValue = " ⚠ " + title
        body.stringValue = message
        iconView.image = icon ?? NSImage(named: NSImage.cautionName)

        let screen = NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        setFrame(NSRect(x: vf.maxX - w - 12, y: vf.minY + 12, width: w, height: h), display: false)
        root.frame = NSRect(x: 0, y: 0, width: w, height: h)
        titleLabel.frame = NSRect(x: 3, y: 3, width: w - 6, height: 18)
        iconView.frame = NSRect(x: 12, y: 30, width: 32, height: 32)
        body.frame = NSRect(x: 54, y: 28, width: w - 64, height: 60)
        var x = w - 8
        for b in buttons.reversed() {
            let bw = RetroButton.width(for: b.title)
            x -= bw
            b.frame = NSRect(x: x, y: h - 32, width: bw, height: 23)
            x -= 6
        }
        orderFrontRegardless()

        dismissWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.dismiss() }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + autoHide, execute: work)
    }

    func dismiss() {
        dismissWork?.cancel()
        orderOut(nil)
    }
}
