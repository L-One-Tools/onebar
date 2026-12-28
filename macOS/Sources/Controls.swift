import AppKit

extension NSColor {
    convenience init(rgb: Int) {
        self.init(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                  blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    static let ink = NSColor(rgb: 0x252D38)
    static let accent = NSColor(rgb: 0x205BA1)
    var legible: NSColor {
        func linear(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let light = 0.2126 * linear(redComponent) + 0.7152 * linear(greenComponent) + 0.0722 * linear(blueComponent)
        return light > 0.179 ? .black : .white
    }
}

enum Palette {
    static let families = [
        [0x153F70,0x1D5792,0x2269AD,0x65A9E1,0x83BDEB],
        [0x25545E,0x2E6C78,0x358A98,0x49B2BD,0x99D5DA],
        [0x415B29,0x5D8134,0x739C40,0x96CB4B,0xC8E6A9],
        [0x333456,0x484B75,0x585C8D,0x7C80AD,0xADB2D3],
        [0x62334F,0x804064,0xA34C7E,0xDB60A0,0xEDABD0],
        [0x5E232A,0x7E3038,0x9B3542,0xC7424C,0xE2A1AB],
        [0x704134,0x945442,0xB5644E,0xEE805F,0xF8BDAF],
        [0x685933,0x907B40,0xB29648,0xEDBC58,0xF7DDA4],
        [0x303D71,0x45558C,0x5D70A8,0x8E9DCA,0xC0C9E6]]
    static let fixed = ["ai博主实验":4,"image lib":0,"one小报":6,"style lib":1,"产品调研":2,
                        "修图":3,"分析整理":5,"常用指令":7,"风格化":8]
    static func color(_ category: String, _ depth: Int) -> NSColor {
        let hash = category.utf16.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
        let index = fixed[category.lowercased()] ?? Int(hash % UInt32(families.count))
        return NSColor(rgb: families[index][min(4,max(0,depth))])
    }
}

class TopView: NSView {
    override var isFlipped: Bool { true }
}

final class Surface: TopView {
    var hover: ((Bool) -> Void)?
    var click: (() -> Void)?
    private var area: NSTrackingArea?
    init(size: NSSize, radius: CGFloat) {
        super.init(frame: NSRect(origin: .zero, size: size))
        wantsLayer = true
        layer?.backgroundColor = NSColor(rgb: 0xEFF2F6).withAlphaComponent(0.98).cgColor
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
        layer?.borderColor = NSColor.white.withAlphaComponent(0.86).cgColor
        layer?.borderWidth = 1
    }
    required init?(coder: NSCoder) { fatalError() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let next = NSTrackingArea(rect: .zero, options: [.inVisibleRect,.activeAlways,.mouseEnteredAndExited],
                                  owner: self, userInfo: nil)
        addTrackingArea(next)
        area = next
    }
    override func mouseEntered(with event: NSEvent) { hover?(true) }
    override func mouseExited(with event: NSEvent) { hover?(false) }
    override func mouseDown(with event: NSEvent) { click?() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class SideScroll: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        if abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) {
            let dx = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 18)
            let limit = max(0, (documentView?.frame.width ?? 0) - contentSize.width)
            contentView.scroll(to: NSPoint(x: min(limit, max(0, contentView.bounds.minX - dx)), y: 0))
            reflectScrolledClipView(contentView)
        } else { super.scrollWheel(with: event) }
    }
}

final class Pill: NSButton, NSDraggingSource {
    var tap: (() -> Void)?
    var dragChanged: ((Bool) -> Void)?
    var file: URL?
    var fill: NSColor? { didSet { needsDisplay = true } }
    var symbol: String? { didSet { needsDisplay = true } }
    var hovered = false { didSet { needsDisplay = true } }
    var error = false
    private var area: NSTrackingArea?
    private var feedback: DispatchWorkItem?
    static let labelFont = NSFont.systemFont(ofSize: 13, weight: .medium)

    init(_ name: String, symbol: String?, tip: String, frame: NSRect, action: @escaping () -> Void) {
        super.init(frame: frame)
        isBordered = false
        title = name
        self.symbol = symbol
        toolTip = tip
        setAccessibilityLabel(name.isEmpty ? tip : name)
        tap = action
        target = self
        self.action = #selector(performTap)
        focusRingType = .none
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func performTap() { tap?() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let next = NSTrackingArea(rect: .zero, options: [.activeAlways,.inVisibleRect,.mouseEnteredAndExited],
                                  owner: self, userInfo: nil)
        addTrackingArea(next)
        area = next
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12)
        let background = fill ?? (title.isEmpty ? .clear : .white)
        background.setFill()
        path.fill()
        if hovered || isHighlighted {
            (fill == nil ? NSColor.accent : NSColor.white).withAlphaComponent(isHighlighted ? 0.2 : 0.1).setFill()
            path.fill()
        }
        if !title.isEmpty {
            NSColor.ink.withAlphaComponent(0.09).setStroke()
            path.lineWidth = 0.8
            path.stroke()
        }
        let foreground = fill?.legible ?? .ink
        let label = feedback == nil ? title : (error ? "读取失败" : "已复制")
        let glyph = feedback == nil ? symbol : (error ? "exclamationmark.circle" : "checkmark")
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.labelFont, .foregroundColor: foreground, .paragraphStyle: paragraph]
        let size = (label as NSString).size(withAttributes: attrs)
        let iconWidth: CGFloat = glyph == nil || label.isEmpty ? 0 : 21
        let width = min(size.width.rounded(.up), max(0, bounds.width - 20 - iconWidth))
        let x = ((bounds.width - width - iconWidth) / 2).rounded()
        if let glyph, let icon = NSImage(systemSymbolName: glyph, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: title.isEmpty ? 14 : 12, weight: .medium))?
            .withSymbolConfiguration(.init(paletteColors: [fill == nil && !title.isEmpty ? .accent : foreground])) {
            let cx = label.isEmpty ? bounds.midX : x + 7
            let rect = NSRect(x: round(cx - icon.size.width/2), y: round(bounds.midY - icon.size.height/2),
                              width: icon.size.width, height: icon.size.height)
            icon.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        (label as NSString).draw(in: NSRect(x: x + iconWidth, y: round(bounds.midY - size.height/2),
                                          width: width, height: ceil(size.height)), withAttributes: attrs)
    }
    func flash(failed: Bool = false) {
        error = failed
        feedback?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.feedback = nil; self?.needsDisplay = true }
        feedback = item
        needsDisplay = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: item)
    }

    override func mouseDown(with event: NSEvent) {
        guard let url = file, let window else { super.mouseDown(with: event); return }
        let origin = event.locationInWindow
        highlight(true)
        defer { highlight(false) }
        while let next = window.nextEvent(matching: [.leftMouseDragged,.leftMouseUp]) {
            let point = next.locationInWindow
            if next.type == .leftMouseUp {
                if bounds.contains(convert(point, from: nil)) { tap?() }
                return
            }
            guard hypot(origin.x-point.x, origin.y-point.y) >= 7 else { continue }
            guard FileManager.default.fileExists(atPath: url.path) else { flash(failed: true); return }
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let p = convert(point, from: nil)
            item.setDraggingFrame(NSRect(x: p.x-16,y: p.y-16,width: 32,height: 32),
                                  contents: NSWorkspace.shared.icon(forFile: url.path))
            dragChanged?(true)
            beginDraggingSession(with: [item], event: next, source: self)
            return
        }
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        dragChanged?(false)
    }
    override func rightMouseDown(with event: NSEvent) {
        guard let file else { return }
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }
}
