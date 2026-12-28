import AppKit
import SwiftUI

@MainActor
private func check(_ success: Bool, _ message: String) {
    if !success { print("FAIL", message); exit(1) }
    print("PASS", message)
}

@MainActor
private func snapshot(_ view: NSView, _ name: String) throws {
    view.layoutSubtreeIfNeeded()
    view.displayIfNeeded()
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw CocoaError(.fileWriteUnknown) }
    view.cacheDisplay(in: view.bounds, to: rep)
    let file = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/\(name).png")
    try rep.representation(using: .png, properties: [:])!.write(to: file)
}

@MainActor
private func pills(_ view: NSView) -> [Pill] {
    if let p = view as? Pill { return [p] }
    return view.subviews.flatMap { pills($0) }
}

extension AppDelegate {
    func runIntegration() {
        setbuf(stdout,nil)
        do {
            let fm = FileManager.default
            let testDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let root = testDir.appendingPathComponent("Workflows", isDirectory: true)
            let suite = UUID().uuidString
            let defaults = UserDefaults(suiteName: suite)!
            let pb = NSPasteboard.withUniqueName()
            defer {
                try? fm.removeItem(at: testDir)
                defaults.removePersistentDomain(forName: suite)
                pb.releaseGlobally()
            }
            try Library.seed(root, samples: Bundle.main.resourceURL!.appendingPathComponent("Workflows"))
            let initial = try Library.children(root)
            check(initial.map(\.name) == ["写作","整理","开发"], "seed, names, sorting")
            let prefs = Preferences(root: root)
            try prefs.save(defaults)
            check(Preferences.load(defaults) == prefs, "preference round trip")
            check(!Preferences(delay: -1).valid && !Preferences(duration: 5001).valid &&
                  !Preferences(dock: false, menu: false).valid, "timing and recovery entry limits")
            for n in [0,2,5,9] {
                var timer = Retraction()
                let one = timer.update(now: 0, blocked: false, preferences: prefs)
                let two = timer.update(now: 0.332, blocked: false, preferences: prefs)
                let three = timer.update(now: 0.667, blocked: false, preferences: prefs)
                check(one == 0 && two == 0 && three == 1, "333 + 333 ms, depth \(n)")
                for i in 0...n {
                    let p = (Double(i)+0.5)/Double(n+1)
                    for j in 0...n {
                        let alpha = Retraction.opacity(progress: p, levels: n, depth: n-1-j)
                        guard abs(alpha - (j<i ? 0 : j==i ? 0.125 : 1)) < 0.00001 else { exit(1) }
                    }
                }
                check(timer.update(now: 1, blocked: true, preferences: prefs) == 0 && timer.leftAt == nil,
                      "deepest first, navigation last, reset, depth \(n)")
            }
            check(Palette.color("Image Lib",8) == Palette.color("Image Lib",4), "fifth tone retained")
            let b = Bar(prefs, clipboard: pb)
            bar = b
            b.refresh()
            b.collapse()
            check(b.header.frame.height == 10 && b.header.isVisible, "top-edge panel")
            (b.header.contentView as? Surface)?.hover?(true)
            check(b.expanded && b.header.frame.height == 52, "hover expansion")
            b.togglePin()
            let write = pills(b.header.contentView!).first { $0.title == "写作" }!
            write.performClick(nil)
            check(b.branch.isVisible && b.path.count == 1, "open category via NSButton")
            pills(b.branch.contentView!).first { $0.title == "调整语气" }!.performClick(nil)
            check(b.path.count == 2, "nested subfolder via NSButton")
            try snapshot(b.header.contentView!, "header")
            try snapshot(b.branch.contentView!, "branch")
            let file = pills(b.branch.contentView!).first { $0.title == "01 更自然" }!
            file.performClick(nil)
            check(try Library.text(file.file!) == pb.string(forType: .string), "exact private pasteboard copy")
            let dragBoard = NSPasteboard.withUniqueName()
            check(dragBoard.writeObjects([file.file! as NSURL]) && dragBoard.string(forType: .fileURL) != nil,
                  "file URL drag payload")
            dragBoard.releaseGlobally()
            b.tick(now: 0, inside: false); b.tick(now: 3, inside: false)
            check(b.expanded, "pin prevents collapse")
            b.togglePin()
            b.tick(now: 4, inside: false); b.tick(now: 4.32, inside: false); b.tick(now: 4.50, inside: false)
            b.tick(now: 4.52, inside: true)
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                check(b.expanded && b.path.count == 2 && b.branch.alphaValue == 1, "return restores levels")
            }
            b.tick(now: 5, inside: false); b.tick(now: 5.667, inside: false)
            check(!b.expanded && !b.branch.isVisible, "retraction complete")
            // Exercise the live run loop when the physical pointer is away from the panels.
            b.show()
            let mouse = NSEvent.mouseLocation
            if !b.header.frame.insetBy(dx: -10,dy: -10).contains(mouse) &&
               !b.branch.frame.insetBy(dx: -10,dy: -10).contains(mouse) {
                let start = ProcessInfo.processInfo.systemUptime
                while b.expanded && ProcessInfo.processInfo.systemUptime - start < 1.6 {
                    RunLoop.current.run(until: Date().addingTimeInterval(0.01))
                }
                let actual = Int(1000 * (ProcessInfo.processInfo.systemUptime - start))
                check(!b.expanded && actual > 320 && actual < 1500, "real two-level retraction \(actual) ms")
            } else { print("SKIP live timing, pointer within panel") }
            let utf16 = root.appendingPathComponent("07_文字.TXT")
            try "中文\r\n".write(to: utf16, atomically: true, encoding: .utf16)
            let utf8 = root.appendingPathComponent("08_内容.MD")
            try Data([0xef,0xbb,0xbf,65]).write(to: utf8)
            try Data().write(to: root.appendingPathComponent("other.pdf"))
            try Data().write(to: root.appendingPathComponent(".hidden.md"))
            try fm.createSymbolicLink(at: root.appendingPathComponent("loop"), withDestinationURL: root)
            try Library.seed(root, samples: root)
            check(try Library.children(root).count == 5, "root prompts, extension filter, skip links, no overwrite")
            check(try Library.text(utf8) == "A" && Library.text(utf16) == "中文\r\n", "UTF-8 BOM and UTF-16")
            var current = initial[0].url
            for _ in 0..<8 {
                current = current.appendingPathComponent("00_深层",isDirectory: true)
                try fm.createDirectory(at: current,withIntermediateDirectories: false)
            }
            for i in 1...130 { try Data().write(to: current.appendingPathComponent("\(i)_示例文件.md")) }
            b.refresh(); b.show(); b.togglePin()
            b.choose(initial[0],depth: 0)
            for i in 1...8 { b.choose(try Library.children(b.path.last!.url).first!,depth: i) }
            check(b.path.count == 9 && b.branch.frame.minY > NSScreen.screens[0].visibleFrame.minY &&
                  pills(b.branch.contentView!).count >= 130, "nine levels and large folder within screen")
            b.collapse(explicit: true)
            settings()
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            let win = NSApp.windows.first { $0.title == "OneBar 设置" }!
            check(win.isVisible && win.frame.width >= 540, "native settings window")
            try snapshot(win.contentView!, "settings")
            win.close()
            print("ALL CHECKS PASSED")
        } catch { print("FAIL", error); exit(1) }
        exit(0)
    }
}
