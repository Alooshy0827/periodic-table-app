import AppKit
import SwiftUI

#if !VERIFY
@main @MainActor final class Application: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var window: TableWindow!
    private var session: Session!

    static func main() {
        let app = NSApplication.shared
        let delegate = Application()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            session = try Session(Catalog.load(Resource.url("elements.json")))
        } catch {
            let alert = NSAlert()
            alert.messageText = "无法读取元素数据"
            alert.informativeText = "请从完整安装包恢复元素周期表。"
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        let screen = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        window = TableWindow(
            session: session, size: NSSize(width: min(1440, screen.width), height: min(900, screen.height)))
        window.setFrameAutosaveName("PeriodicTable.NativeWindow")
        NSApp.mainMenu = menu()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
        NSApp.activate()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { window.makeKeyAndOrderFront(nil) }
        return true
    }

    private func menu() -> NSMenu {
        let top = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let menu = NSMenu(title: title)
            top.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
            return menu
        }
        func add(
            _ m: NSMenu, _ text: String, _ action: Selector, _ key: String = "",
            _ flags: NSEvent.ModifierFlags = .command
        ) {
            let item = m.addItem(withTitle: text, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = flags
            if self.responds(to: action) { item.target = self }
        }
        let app = submenu("元素周期表")
        add(app, "关于元素周期表", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
        app.addItem(.separator())
        add(app, "隐藏元素周期表", #selector(NSApplication.hide(_:)), "h")
        add(app, "隐藏其他", #selector(NSApplication.hideOtherApplications(_:)), "h", [.option, .command])
        add(app, "显示全部", #selector(NSApplication.unhideAllApplications(_:)))
        app.addItem(.separator())
        add(app, "退出元素周期表", #selector(NSApplication.terminate(_:)), "q")

        let edit = submenu("编辑")
        add(edit, "撤销", Selector(("undo:")), "z")
        add(edit, "重做", Selector(("redo:")), "z", [.command, .shift])
        edit.addItem(.separator())
        add(edit, "剪切", #selector(NSText.cut(_:)), "x")
        add(edit, "复制", #selector(NSText.copy(_:)), "c")
        add(edit, "粘贴", #selector(NSText.paste(_:)), "v")
        add(edit, "全选", #selector(NSText.selectAll(_:)), "a")
        edit.addItem(.separator())
        add(edit, "搜索元素", #selector(search), "f")
        add(edit, "复制元素摘要", #selector(copyElement), "c", [.command, .shift])

        let view = submenu("视图")
        for (i, mode) in MapMode.allCases.enumerated() {
            add(view, mode.rawValue, #selector(map(_:)), String(i + 1))
            view.items.last?.tag = i
        }
        view.addItem(.separator())
        add(view, "展开原子 / 返回周期表", #selector(expand), "e")
        add(view, "固定 / 取消固定", #selector(fix), "p")
        add(view, "指针光效", #selector(changeLight(_:)))
        view.items.last?.state = session.reflections ? .on : .off
        let appearance = NSMenu(title: "外观")
        appearance.delegate = self
        view.addItem(withTitle: "外观", action: nil, keyEquivalent: "").submenu = appearance
        for mode in AppearanceMode.allCases {
            add(appearance, mode.title, #selector(setAppearance(_:)))
            appearance.items.last?.representedObject = mode.rawValue
        }
        add(view, "切换浅色 / 深色主题", #selector(theme), "t", [.command, .shift])
        add(view, "恢复常温与默认视图", #selector(reset), "r", [.command, .shift])
        view.addItem(.separator())
        add(view, "实际大小", #selector(actualSize), "0")
        add(view, "放大", #selector(larger), "=")
        add(view, "缩小", #selector(smaller), "-")
        add(view, "切换全屏", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])

        let windows = submenu("窗口")
        add(windows, "关闭", #selector(NSWindow.performClose(_:)), "w")
        add(windows, "最小化", #selector(NSWindow.performMiniaturize(_:)), "m")
        add(windows, "缩放", #selector(NSWindow.performZoom(_:)))
        windows.addItem(.separator())
        add(windows, "前置全部窗口", #selector(NSApplication.arrangeInFront(_:)))
        NSApp.windowsMenu = windows
        return top
    }
    @objc private func map(_ sender: NSMenuItem) { session.mode = MapMode.allCases[sender.tag] }
    @objc private func search() {
        window.makeKeyAndOrderFront(nil)
        session.focusSearch()
    }
    @objc private func copyElement() { session.copy() }
    @objc private func expand() { session.toggleFocus() }
    @objc private func fix() { session.flipPin() }
    @objc private func changeLight(_ sender: NSMenuItem) {
        session.reflections.toggle()
        sender.state = session.reflections ? .on : .off
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in menu.items {
            item.state = item.representedObject as? String == session.appearanceMode.rawValue ? .on : .off
        }
    }
    @objc private func setAppearance(_ item: NSMenuItem) {
        guard let key = item.representedObject as? String, let mode = AppearanceMode(rawValue: key) else { return }
        session.appearanceMode = mode
    }
    @objc private func theme() { session.toggleAppearance() }
    @objc private func reset() { session.reset() }
    @objc private func actualSize() { session.zoom = 1 }
    @objc private func larger() {
        session.zoom = min(session.zoom + 0.1, window.frame.width / 960, window.frame.height / 680)
    }
    @objc private func smaller() { session.zoom = max(0.8, session.zoom - 0.1) }
}
#endif
