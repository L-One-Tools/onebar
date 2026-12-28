import AppKit

extension NSScreen {
    var displayID: UInt32 { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 }
}

@MainActor
final class Bar {
    var prefs: Preferences
    let clipboard: NSPasteboard
    let header = Bar.panel()
    let branch = Bar.panel()
    var settings: () -> Void = {}
    var alert: (String) -> Void = { _ in }
    private(set) var expanded = false
    private(set) var pinned = false
    private var dragging = false
    private var categories = [Entry]()
    private(set) var path = [Entry]()
    private var rows = [[Entry]]()
    private var selected: URL?
    private var navOffset: CGFloat = 0
    private var navScroll: SideScroll?
    private var buttons = [URL:Pill]()
    private var levels = [NSView]()
    private var clock = Retraction()
    private var timer: Timer?
    private var awaitingExit = false
    private var readError: String?
    private var visible: NSRect {
        let screens = NSScreen.screens
        return (screens.first { $0.displayID == prefs.screenID } ?? screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1000, height: 700)
    }

    init(_ prefs: Preferences, clipboard: NSPasteboard = .general) {
        self.prefs = prefs
        self.clipboard = clipboard
    }
    static func panel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless,.nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.hasShadow = true
        panel.animationBehavior = .none
        panel.title = "OneBar"
        return panel
    }

    func refresh() {
        do {
            categories = try Library.children(prefs.root)
            readError = nil
        } catch {
            categories = []
            readError = error.localizedDescription
        }
        path = []
        rows = []
        navOffset = 0
        selected = nil
        if expanded { render() }
    }

    func collapse(explicit: Bool = false) {
        timer?.invalidate()
        timer = nil
        clock.leftAt = nil
        expanded = false
        if explicit { pinned = false }
        branch.orderOut(nil)
        levels = []
        buttons = [:]
        navScroll = nil
        let size = NSSize(width: 178, height: 10)
        let handle = Surface(size: size, radius: 5)
        handle.layer?.maskedCorners = [.layerMinXMaxYCorner,.layerMaxXMaxYCorner]
        let line = NSView(frame: NSRect(x: 66,y: 3,width: 46,height: 3))
        line.wantsLayer = true
        line.layer?.cornerRadius = 1.5
        line.layer?.backgroundColor = NSColor(rgb: 0x8592A3).cgColor
        handle.addSubview(line)
        handle.toolTip = "OneBar · 移入展开"
        awaitingExit = explicit && header.frame.contains(NSEvent.mouseLocation)
        handle.hover = { [weak self] inside in
            guard let self, !self.expanded else { return }
            if !inside { self.awaitingExit = false }
            if inside && !self.awaitingExit { self.show() }
        }
        handle.click = { [weak self] in self?.show() }
        place(header, handle, center: visible.midX, top: visible.maxY)
        if !header.frame.contains(NSEvent.mouseLocation) { awaitingExit = false }
    }

    func show() {
        if expanded { cancel(); return }
        expanded = true
        render()
        monitor()
    }
    func reposition() {
        if expanded { render() } else { collapse() }
    }
    func togglePin() {
        pinned.toggle()
        if !expanded { show() } else {
            navOffset = navScroll?.contentView.bounds.minX ?? 0
            render()
            monitor()
        }
    }
    func openRoot() {
        guard FileManager.default.fileExists(atPath: prefs.root.path), NSWorkspace.shared.open(prefs.root) else {
            alert("无法打开工作流文件夹，请在设置中重新选择。")
            return
        }
    }

    private func place(_ panel: NSPanel, _ view: NSView, center: CGFloat, top: CGFloat) {
        let w = view.frame.width, h = view.frame.height
        let screen = visible
        let x = min(max(center - w/2, screen.minX + 6), screen.maxX - w - 6)
        panel.setFrame(NSRect(x: round(x),y: top-h,width: w,height: h), display: false)
        panel.contentView = view
        panel.alphaValue = 1
        panel.invalidateShadow()
        panel.orderFrontRegardless()
    }

    func choose(_ item: Entry, depth: Int) {
        cancel()
        if !item.folder {
            do {
                let value = try Library.text(item.url)
                clipboard.clearContents()
                guard clipboard.setString(value, forType: .string) else { throw CocoaError(.fileWriteUnknown) }
                selected = item.url
                updateColors()
                buttons[item.url]?.flash()
            } catch {
                buttons[item.url]?.flash(failed: true)
                alert("无法复制“\(item.name)”。\n\(error.localizedDescription)")
            }
            return
        }
        let same = path.indices.contains(depth) && path[depth] == item
        do {
            let next = same ? [] : try Library.children(item.url)
            path = Array(path.prefix(depth))
            rows = Array(rows.prefix(depth))
            if !same { path.append(item); rows.append(next) }
            selected = nil
            navOffset = navScroll?.contentView.bounds.minX ?? 0
            render()
        } catch { alert("无法读取“\(item.name)”。\n\(error.localizedDescription)") }
    }

    private func updateColors() {
        for (depth, entries) in ([categories] + rows).enumerated() {
            for entry in entries {
                let chosen = entry.url == selected || (path.indices.contains(depth) && path[depth] == entry)
                buttons[entry.url]?.fill = !chosen ? nil : depth == 0 ? .ink :
                    Palette.color(path.first?.name ?? "", depth-1)
            }
        }
    }

    private func entryButton(_ item: Entry, depth: Int, frame: NSRect) -> Pill {
        let open = path.indices.contains(depth) && path[depth] == item
        let symbol = item.folder ? (open ? "chevron.up" : "chevron.down") : "doc.text"
        let tip = (item.folder ? "展开或收起" : "单击复制 · 拖出文件 · 右键在 Finder 中显示") + "\n" + item.url.path
        let b = Pill(item.name, symbol: symbol, tip: tip, frame: frame) { [weak self] in
            self?.choose(item, depth: depth)
        }
        if !item.folder {
            b.file = item.url
            b.dragChanged = { [weak self] active in
                self?.dragging = active
                self?.branch.ignoresMouseEvents = active
                self?.header.ignoresMouseEvents = active
                self?.branch.alphaValue = active ? 0.2 : 1
                self?.cancel()
            }
        }
        buttons[item.url] = b
        return b
    }

    private func cellWidth(_ entries: [Entry]) -> CGFloat {
        let widest = entries.map { ($0.name as NSString).size(withAttributes: [.font: Pill.labelFont]).width }.max() ?? 0
        return min(224, max(94, ceil(widest) + 48))
    }

    private func render() {
        cancel()
        levels = []
        buttons = [:]
        let screen = visible
        let w = cellWidth(categories)
        let contentWidth: CGFloat = categories.isEmpty ? 216 : CGFloat(categories.count) * (w+6) - 6
        let tools: CGFloat = 202
        let width = min(contentWidth + tools + 18, screen.width - 16)
        let main = Surface(size: NSSize(width: width,height: 52), radius: 18)
        main.hover = { [weak self] in self?.hoverChanged($0) }
        let scroll = SideScroll(frame: NSRect(x: 9,y: 8,width: width-tools-18,height: 36))
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        let nav = TopView(frame: NSRect(x: 0,y: 0,width: contentWidth,height: 36))
        for (i,item) in categories.enumerated() {
            nav.addSubview(entryButton(item, depth: 0, frame: NSRect(x: CGFloat(i)*(w+6),y: 0,width: w,height: 36)))
        }
        if categories.isEmpty {
            let empty = Pill(readError == nil ? "添加 .md 或 .txt 文件" : "目录不可用 · 更改设置",
                             symbol: "folder", tip: readError ?? "打开工作流文件夹", frame: nav.bounds) { [weak self] in
                if self?.readError == nil { self?.openRoot() } else { self?.settings() }
            }
            nav.addSubview(empty)
        }
        scroll.documentView = nav
        main.addSubview(scroll)
        navScroll = scroll
        scroll.contentView.scroll(to: NSPoint(x: min(navOffset,max(0,contentWidth-scroll.frame.width)), y: 0))
        let divider = NSBox(frame: NSRect(x: scroll.frame.maxX + 9,y: 14,width: 1,height: 24))
        divider.boxType = .separator
        main.addSubview(divider)
        let actions: [(String,String,()->Void)] = [
            (pinned ? "pin.fill" : "pin", pinned ? "取消固定" : "固定展开", { [weak self] in self?.togglePin() }),
            ("folder", "打开工作流文件夹", { [weak self] in self?.openRoot() }),
            ("arrow.clockwise", "重新读取工作流", { [weak self] in self?.refresh() }),
            ("gearshape", "OneBar 设置", { [weak self] in self?.settings() }),
            ("xmark", prefs.quitOnClose ? "退出 OneBar" : "收起 OneBar", { [weak self] in
                if self?.prefs.quitOnClose == true { NSApp.terminate(nil) } else { self?.collapse(explicit: true) }
            })
        ]
        for (i,action) in actions.enumerated() {
            let f = NSRect(x: scroll.frame.maxX+17+CGFloat(i)*37, y: 8, width: 36, height: 36)
            let b = Pill("", symbol: action.0, tip: action.1, frame: f, action: action.2)
            if i == 0 && pinned { b.fill = .accent }
            main.addSubview(b)
        }
        place(header, main, center: screen.midX, top: screen.maxY)
        if let first = path.first, let button = buttons[first.url] {
            let anchor = header.frame.minX + button.convert(button.bounds, to: main).midX
            renderRows(center: min(header.frame.maxX-18, max(header.frame.minX+18, anchor)))
        } else { branch.orderOut(nil) }
        updateColors()
    }

    private func renderRows(center: CGFloat) {
        let limit = min(900, visible.width-32)
        let widths = rows.map { cellWidth($0) }
        let columns = rows.indices.map { max(1, min(rows[$0].count, Int((limit-14)/(widths[$0]+6)))) }
        var width: CGFloat = 220
        for i in rows.indices { width = max(width, CGFloat(columns[i]) * (widths[i]+6) + 14) }
        let doc = TopView(frame: .zero)
        var y: CGFloat = 8
        for (i,items) in rows.enumerated() {
            let cols = columns[i], w = widths[i]
            let h = CGFloat(max(1,(items.count+cols-1)/cols)) * 40
            let level = TopView(frame: NSRect(x: 0,y: y,width: width,height: h))
            for (j,item) in items.enumerated() {
                let x = (width - CGFloat(cols)*(w+6)+6)/2 + CGFloat(j%cols)*(w+6)
                let rect = NSRect(x: x,y: CGFloat(j/cols)*40,width: w,height: 34)
                level.addSubview(entryButton(item, depth: i+1, frame: rect))
            }
            if items.isEmpty {
                let folder = path[i].url
                level.addSubview(Pill("空文件夹 · 在 Finder 打开", symbol: "folder", tip: folder.path,
                                      frame: NSRect(x: 10,y: 0,width: width-20,height: 34)) {
                    NSWorkspace.shared.open(folder)
                })
            }
            levels.append(level)
            doc.addSubview(level)
            y += h
        }
        let height = min(y+2, max(70,visible.height-76))
        doc.setFrameSize(NSSize(width: width,height: y+2))
        let base = Surface(size: NSSize(width: width,height: height), radius: 16)
        base.hover = { [weak self] in self?.hoverChanged($0) }
        let scroll = NSScrollView(frame: base.bounds)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = y+2 > height
        scroll.scrollerStyle = .overlay
        scroll.documentView = doc
        base.addSubview(scroll)
        place(branch, base, center: center, top: header.frame.minY-2)
        let start = max(0, min(y+2-height, (levels.last?.frame.minY ?? 0)-48))
        scroll.contentView.scroll(to: NSPoint(x: 0,y: start))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    private func hoverChanged(_ entered: Bool) {
        guard expanded, !pinned else { return }
        if entered { cancel() } else { timer?.fireDate = Date() }
    }

    private func monitor() {
        timer?.invalidate()
        timer = nil
        guard expanded && !pinned else { return }
        let t = Timer(timeInterval: 1/60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { return }
                let p = NSEvent.mouseLocation
                let inside = self.header.frame.insetBy(dx: -2,dy: -3).contains(p) ||
                    (self.branch.isVisible && self.branch.frame.insetBy(dx: -2,dy: -3).contains(p))
                self.tick(now: ProcessInfo.processInfo.systemUptime, inside: inside)
                // No animation frames to draw while the pointer is inside.
                if inside || self.dragging { timer.fireDate = Date(timeIntervalSinceNow: 0.08) }
            }
        }
        timer = t
        RunLoop.main.add(t, forMode: .common)
    }
    private func cancel() {
        clock.leftAt = nil
        if header.alphaValue != 1 { header.alphaValue = 1 }
        if !dragging && branch.alphaValue != 1 { branch.alphaValue = 1 }
        for level in levels where level.alphaValue != 1 { level.alphaValue = 1 }
    }
    func tick(now: Double, inside: Bool) {
        guard expanded, !dragging else { return }
        if pinned || inside {
            if clock.leftAt != nil { cancel() }
            return
        }
        let p = clock.update(now: now, blocked: false, preferences: prefs,
                             reducedMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        guard p > 0 else { return }
        if p >= 1 { collapse(); return }
        for (i,v) in levels.enumerated() {
            v.alphaValue = Retraction.opacity(progress: p, levels: levels.count, depth: i)
        }
        branch.alphaValue = levels.first?.alphaValue ?? 1
        header.alphaValue = Retraction.opacity(progress: p, levels: levels.count, depth: -1)
    }
}
