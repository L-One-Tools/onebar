import SwiftUI
import ServiceManagement

// Select the property wrapper explicitly when using command-line SDKs without SwiftUIMacros.
typealias FormState<Value> = State<Value>

struct SettingsView: View {
    @FormState var draft: Preferences
    @FormState var delay: String
    @FormState var duration: String
    @FormState private var login = SMAppService.mainApp.status
    @FormState private var problem: String?
    let apply: (Preferences) -> Void
    let dismiss: () -> Void
    init(_ prefs: Preferences, apply: @escaping (Preferences) -> Void, dismiss: @escaping () -> Void) {
        _draft = State(initialValue: prefs)
        _delay = State(initialValue: String(prefs.delay))
        _duration = State(initialValue: String(prefs.duration))
        self.apply = apply
        self.dismiss = dismiss
    }
    private func browse() {
        let panel = NSOpenPanel()
        panel.title = "选择工作流文件夹"
        panel.prompt = "选择"
        panel.directoryURL = draft.root
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url { draft.root = url }
    }
    private func save() {
        guard let d = Int(delay), (0...10000).contains(d),
              let a = Int(duration), (200...5000).contains(a) else {
            problem = "停留时间应为 0–10000 毫秒，动画时间应为 200–5000 毫秒。"
            return
        }
        guard draft.dock || draft.menu else { problem = "请至少保留一个应用入口。"; return }
        do { _ = try Library.children(draft.root) }
        catch { problem = "无法读取所选文件夹。\n" + error.localizedDescription; return }
        draft.delay = d
        draft.duration = a
        apply(draft)
    }
    private func changeLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            problem = "无法更改登录项。请先将 OneBar 放入“应用程序”文件夹，再从那里打开。\n" + error.localizedDescription
        }
        login = SMAppService.mainApp.status
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56,height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text("OneBar").font(.title2.bold())
                    Text("单击复制全文，拖动发送文件，右键在 Finder 中显示。")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
            }.padding(.horizontal,24).padding(.top,12)
            Form {
                Section("工作流文件夹") {
                    HStack {
                        Image(systemName: "folder.fill").foregroundStyle(.blue)
                        Text((draft.root.path as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1).truncationMode(.middle).help(draft.root.path)
                        Spacer()
                        Button("打开") {
                            if !NSWorkspace.shared.open(draft.root) { problem = "无法打开所选文件夹。" }
                        }
                        Button("选择…") { browse() }
                    }
                    HStack {
                        Text("按文件夹分类，支持 .md 和 .txt 文件。").foregroundStyle(.secondary)
                        Spacer()
                        Button("恢复默认目录") { draft.root = Library.defaultRoot }
                            .disabled(draft.root.path == Library.defaultRoot.path)
                    }
                }
                Section("悬浮条") {
                    Picker("显示位置", selection: $draft.screenID) {
                        Text("主显示器").tag(UInt32(0))
                        ForEach(NSScreen.screens, id: \.displayID) { screen in
                            Text(screen.localizedName).tag(screen.displayID)
                        }
                        if draft.screenID != 0 && !NSScreen.screens.contains(where: { $0.displayID == draft.screenID }) {
                            Text("显示器未连接，暂用主显示器").tag(draft.screenID)
                        }
                    }
                    Picker("点按关闭按钮时", selection: $draft.quitOnClose) {
                        Text("收起到屏幕顶部").tag(false)
                        Text("退出 OneBar").tag(true)
                    }
                    HStack {
                        Text("离开后停留")
                        TextField("333", text: $delay).frame(width: 56).labelsHidden().textFieldStyle(.roundedBorder)
                        Text("毫秒").foregroundStyle(.secondary)
                        Spacer()
                        Text("回收动画")
                        TextField("333", text: $duration).frame(width: 56).labelsHidden().textFieldStyle(.roundedBorder)
                        Text("毫秒").foregroundStyle(.secondary)
                        Button("重置") { delay = "333"; duration = "333" }
                    }
                }
                Section("系统集成") {
                    Toggle("在菜单栏中显示", isOn: $draft.menu).disabled(!draft.dock && draft.menu)
                    Toggle("在程序坞中显示", isOn: $draft.dock).disabled(!draft.menu && draft.dock)
                    HStack {
                        Toggle("登录时打开", isOn: Binding(get: { login == .enabled || login == .requiresApproval },
                                                          set: changeLogin))
                        Spacer()
                        Button("系统设置…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    Text(login == .requiresApproval ? "请在系统设置的登录项中允许 OneBar。" :
                            "登录项更改会立即生效。请先将应用移入“应用程序”文件夹。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.formStyle(.grouped)
            Divider()
            HStack {
                Button("显示应用位置") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                Spacer()
                Button("取消", action: dismiss).keyboardShortcut(.cancelAction)
                Button("保存设置", action: save).keyboardShortcut(.defaultAction)
            }.padding(.horizontal,20).padding(.vertical,14)
        }
        .frame(width: 540, height: min(660, (NSScreen.main?.visibleFrame.height ?? 800)-50))
        .background(Color(nsColor: .windowBackgroundColor))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login = SMAppService.mainApp.status
        }
        .alert("OneBar", isPresented: Binding(get: { problem != nil },set: { if !$0 { problem = nil } })) {
            Button("好") { problem = nil }
        } message: { Text(problem ?? "") }
    }
}
