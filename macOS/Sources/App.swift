import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var bar: Bar!
    private var status: NSStatusItem?
    private var preferencesWindow: NSWindow?
    private var prefs = Preferences.load(.standard)
    private var ready = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if TESTING
        runIntegration()
        return
        #else
        if let id = Bundle.main.bundleIdentifier,
           let previous = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .first(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && $0.isFinishedLaunching }) {
            NSWorkspace.shared.openApplication(at: previous.bundleURL ?? Bundle.main.bundleURL,
                                                configuration: NSWorkspace.OpenConfiguration())
            NSApp.terminate(nil)
            return
        }
        bar = Bar(prefs)
        bar.settings = { [weak self] in self?.settings() }
        bar.alert = { [weak self] message in self?.problem(message) }
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem); appItem.submenu = menu()
        let edit = NSMenu(title: "编辑")
        for (name, action, key) in [("撤销","undo:","z"),("剪切","cut:","x"),("拷贝","copy:","c"),
                                    ("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.addItem(withTitle: name, action: NSSelectorFromString(action),keyEquivalent: key)
        }
        let editItem = NSMenuItem(); main.addItem(editItem); editItem.submenu = edit
        NSApp.mainMenu = main
        configure()
        do {
            if let samples = Bundle.main.resourceURL?.appendingPathComponent("Workflows") {
                try Library.seed(Library.defaultRoot, samples: samples)
            }
        } catch { problem("无法创建默认工作流。\n" + error.localizedDescription) }
        bar.refresh()
        bar.collapse()
        NotificationCenter.default.addObserver(self, selector: #selector(reposition),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.preferencesWindow?.isVisible != true, event.keyCode == 53,
                  self.bar.expanded else { return event }
            self.bar.collapse(explicit: true)
            return nil
        }
        ready = true
        #endif
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if ready {
            if preferencesWindow?.isVisible == true { preferencesWindow?.makeKeyAndOrderFront(nil) }
            else { bar.show() }
        }
        return true
    }

    @objc func reposition() { bar.reposition() }
    @objc func show() { bar.show() }
    @objc func pin() { bar.togglePin() }
    @objc func refresh() { bar.refresh(); bar.show() }
    @objc func folder() { bar.openRoot() }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func about() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    func menu() -> NSMenu {
        let m = NSMenu(title: "OneBar")
        m.delegate = self
        func item(_ name: String, _ action: Selector, _ key: String = "", _ symbol: String? = nil) {
            let i = m.addItem(withTitle: name,action: action,keyEquivalent: key)
            i.target = self
            if let symbol { i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        }
        item("关于 OneBar",#selector(about))
        m.addItem(.separator())
        item("显示 OneBar",#selector(show),"","rectangle.topthird.inset.filled")
        item("固定展开",#selector(pin),"","pin")
        item("打开工作流文件夹",#selector(folder),"o","folder")
        item("重新读取工作流",#selector(refresh),"r","arrow.clockwise")
        m.addItem(.separator())
        item("设置…",#selector(settings),",","gearshape")
        item("退出 OneBar",#selector(quit),"q")
        return m
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in menu.items where item.action == #selector(pin) { item.state = bar?.pinned == true ? .on : .off }
    }

    private func configure() {
        NSApp.setActivationPolicy(prefs.dock ? .regular : .accessory)
        if prefs.menu && status == nil {
            let s = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            s.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "OneBar")
            s.button?.toolTip = "OneBar"
            s.menu = menu()
            status = s
        } else if !prefs.menu, let old = status {
            NSStatusBar.system.removeStatusItem(old)
            status = nil
        }
    }

    func problem(_ message: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "OneBar"
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    @objc func settings() {
        NSApp.activate()
        if preferencesWindow?.isVisible == true {
            preferencesWindow?.makeKeyAndOrderFront(nil)
            return
        }
        let view = SettingsView(prefs, apply: { [weak self] p in
            guard let self else { return }
            do {
                try p.save(.standard)
                self.preferencesWindow?.close()
                self.prefs = p
                self.configure()
                self.bar.prefs = p
                self.bar.refresh()
                self.bar.reposition()
            } catch { self.problem(error.localizedDescription) }
        }, dismiss: { [weak self] in self?.preferencesWindow?.close() })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "OneBar 设置"
        window.styleMask = [.titled,.closable,.miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        preferencesWindow = window
    }
}

@main
struct OneBar {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
