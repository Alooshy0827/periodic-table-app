import AppKit
import ScreenCaptureKit
import SwiftUI

// This test executable is never linked into the installed application. All
// generated mouse events are addressed to its own window, never the desktop.
@main @MainActor final class Checks: NSObject, NSApplicationDelegate {
    let domain = "periodic-table.tests." + UUID().uuidString
    let capture = ProcessInfo.processInfo.environment["PT_PREVIEW"]
    var s: Session!
    var win: TableWindow!
    var serial = 0

    static func main() {
        let app = NSApplication.shared
        let delegate = Checks()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    struct Failed: Error, CustomStringConvertible { let description: String }
    func require(_ ok: Bool, _ message: String) throws {
        if !ok { throw Failed(description: message) }
    }
    func wait(_ ms: Int) async throws { try await Task.sleep(for: .milliseconds(ms)) }
    func expect(_ message: String, _ match: () -> Bool) async throws {
        for _ in 0..<50 {
            if match() { return }
            try await wait(12)
        }
        try require(match(), message)
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task {
            do {
                let data = try Catalog.load(Resource.url("elements.json"))
                let prefs = UserDefaults(suiteName: domain)!
                prefs.set("dark", forKey: "pt-theme")
                self.s = Session(data, prefs: prefs)
                try require(s.appearanceMode == .system, "Legacy preference blocked system appearance")
                try await self.checkData()
                self.win = TableWindow(session: s, size: NSSize(width: 1440, height: 891))
                if capture != nil {
                    win.makeKeyAndOrderFront(nil)
                    NSApp.activate()
                    win.makeFirstResponder(nil)
                    try await self.previews()
                } else {
                    win.orderBack(nil)
                    try await self.checkAppearance()
                    try await self.checkLight()
                    try await self.checkWindow()
                }
                print("PASS native macOS suite")
                UserDefaults.standard.removePersistentDomain(forName: domain)
                NSApp.terminate(nil)
            } catch {
                print("FAILED:", error)
                UserDefaults.standard.removePersistentDomain(forName: domain)
                exit(1)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 180) {
            print("Timeout")
            exit(2)
        }
    }
    // Simulate inherited AppKit changes only in this test process.
    func checkAppearance() async throws {
        let saved = NSApp.appearance
        defer { NSApp.appearance = saved }
        let prefs = UserDefaults(suiteName: domain)!
        func check(_ target: NSAppearance.Name) async throws {
            try await expect("Appearance did not reach window") {
                win.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == target
            }
            if s.light.liveCount > 0 {
                try await expect("Glass palette did not match the window") {
                    s.light.gridIsDark == (target == .darkAqua)
                }
            }
        }
        s.jump(s.data[79])
        s.temperature = 1270
        NSApp.appearance = NSAppearance(named: .aqua)
        try await wait(200)
        try await check(.aqua)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        try await check(.darkAqua)
        s.toggleAppearance()
        try await check(.aqua)
        try require(Session(s.data, prefs: prefs).appearanceMode == .light, "Manual selection lost")
        s.appearanceMode = .dark
        NSApp.appearance = NSAppearance(named: .aqua)
        try await wait(120)
        try await check(.darkAqua)
        s.appearanceMode = .system
        try await check(.aqua)
        try require(Session(s.data, prefs: prefs).appearanceMode == .system, "System preference lost")
        try require(
            s.pinnedElement?.number == 79 && s.temperature == 1270, "Appearance reset selection or temperature")
        s.reset()
        s.select(s.data[26], pinned: false)
        print("✓ Inherited light and dark, manual overrides, restore system and relaunch")
    }

    func checkTemperatures() throws {
        s.choosePhase(.liquid)
        for k in Array(0...6000) + [6000, 299, 298, 297, 0, 5989, 248, 19, 1811, 1381, 298] {
            s.temperature = k
            var counts = [Phase: Int]()
            var liquids = [Int]()
            for item in s.data.elements {
                let state = item.phase(at: k)
                try require(
                    s.marks[item.number - 1].phase == state, "Cached phase differs at \(k) K for \(item.symbol)")
                try require(s.marks[item.number - 1].dim == (state != .liquid), "Filter brightness at \(k) K")
                counts[state, default: 0] += 1
                if state == .liquid { liquids.append(item.number) }
            }
            try require(
                counts == s.counts && s.results.map(\.number) == liquids && Set(liquids) == s.highlighted,
                "Phase filter or counts at \(k) K")
        }
        s.reset()
        s.select(s.data[26], pinned: false)
        print("✓ Every integer 0…6000 K, all 118 states, counts, liquid filter and reverse jumps")
    }
    func checkData() async throws {
        try checkTemperatures()
        let index = ElementIndex(s.data)
        for item in s.data.elements {
            for q in [item.nameZh, item.nameEn, String(item.number), item.symbol] {
                try require(index.search(q) == [item], "Search result for \(q)")
            }
            try require(index.search(item.pinyin).contains(item), "Pinyin for \(item.symbol)")
            try require(item.phase(at: 298) == item.phase, "Recorded state \(item.symbol)")
        }
        try require(index.search("tie").first?.number == 26 && index.search("lǚ").first?.number == 13, "Tones")
        try require(index.search("001").first?.number == 1 && index.search("119").isEmpty, "Numeric IDs")
        try require(s.counts[.liquid] == 2 && s.counts.values.reduce(0, +) == 118, "Room temperature")
        for (k, phase) in [(1810, Phase.solid), (1811, .liquid), (3134, .gas)] {
            s.temperature = k
            try require(s.currentPhase == phase && s.counts.values.reduce(0, +) == 118, "Iron at \(k) K")
        }
        s.reset()
        s.choosePhase(.liquid)
        try require(s.results.map(\.symbol) == ["Br", "Hg"], "Liquid filter")
        s.chooseFamily("halogen")
        try require(s.results.map(\.symbol) == ["Br"], "Combined filter")
        s.clearFilters()
        s.query = "Fe"
        s.submitSearch()
        try require(s.pinned && s.element.number == 26 && s.summaryText.contains("Iron"), "Search pin")
        s.clearFilters()
        s.movePointer(to: s.data[8])
        try require(s.pinnedElement == s.data[26] && s.element.number == 26, "Pinned selection changed")
        s.movePointer(to: nil)
        try require(s.gridFocus?.number == 26 && s.preview == nil, "Cursor exit removed a pin")
        s.escape()
        try require(s.gridFocus == nil, "Esc left selection")
        for n in [6, 7, 8, 26, 118, 57, 90, 11] {
            s.movePointer(to: s.data[n])
            try require(s.preview?.number == n && s.element.number == n && !s.pinned, "Delayed preview \(n)")
            try require(s.marks[n - 1].visible && s.marks.filter(\.visible).count == 1, "Multiple hover markers")
        }
        s.movePointer(to: nil)
        try require(s.gridFocus == nil && s.marks.allSatisfy { !$0.visible }, "Sticky hover after leaving grid")
        try await wait(110)
        try require(s.gridFocus == nil && s.element.number == 11, "Late preview after exit")
        s.movePointer(to: s.data[11])
        s.click(s.data[11])
        try require(s.pinnedElement == s.data[11] && s.preview == nil, "Preview failed to pin")
        s.click(s.data[11])
        try require(!s.pinned && s.preview == s.data[11], "Click again should return to preview")
        s.movePointer(to: nil)
        s.choosePhase(.liquid)
        s.movePointer(to: s.data[26])
        try require(s.gridFocus == nil, "Excluded element previewed")
        s.movePointer(to: s.data[80])
        try require(s.preview?.number == 80, "Matching filtered preview ignored")
        s.clearFilters()
        try require(s.gridFocus == nil, "Stale filtered preview")
        s.select(s.data[26], pinned: false)
        s.navigate(.down)
        try require(s.element.number == 44 && s.gridFocus?.number == 44 && !s.pinned, "Column navigation")
        s.navigate(.up)
        try require(s.element.number == 26, "Column return")
        s.movePointer(to: nil)
        try require(AtomRenderer.shared != nil, "Metal shader")
        print("✓ 118 records, symbols, pinyin, state boundaries, filtering, preview, pinning, Metal")
    }

    func post(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, _ count: Int = 1) {
        let position = NSPoint(x: x, y: win.frame.height - y)
        serial += 1
        let event = NSEvent.mouseEvent(
            with: type, location: position, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
            context: nil, eventNumber: serial, clickCount: count, pressure: 1)!
        NSApp.postEvent(event, atStart: false)
    }
    func click(_ x: CGFloat, _ y: CGFloat) {
        post(.leftMouseDown, x, y)
        post(.leftMouseUp, x, y)
    }
    func key(_ code: UInt16, _ char: String = "") {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
            context: nil, characters: char, charactersIgnoringModifiers: char, isARepeat: false, keyCode: code)!
        win.sendEvent(event)
    }
    func checkLight() async throws {
        // High-contrast or reduced-transparency users intentionally get no highlights.
        let ws = NSWorkspace.shared
        if ws.accessibilityDisplayShouldIncreaseContrast || ws.accessibilityDisplayShouldReduceTransparency { return }
        try await wait(360)
        try require(s.reflections && s.light.liveCount >= 5, "Missing pointer highlights")
        s.select(s.data[26], pinned: true)
        for scale in [CGFloat(1), 0.8, 1.2] {
            s.zoom = scale
            try await wait(300)
            let layout = Layout(CGSize(width: win.frame.width / scale, height: win.frame.height / scale))
            let top = layout.bar + (layout.content - layout.legend - layout.console - layout.matrix) / 2
            var maxError = CGFloat.zero
            let start = CACurrentMediaTime()
            for i in 0..<1800 {
                let center = layout.rect(1 + i % 18, 4 + (i / 18) % 4)
                let x = center.midX + sin(CGFloat(i)) * center.width * 0.3
                let y = center.midY + cos(CGFloat(i)) * center.height * 0.3
                let p = NSPoint(x: scale * (layout.edge + x), y: win.frame.height - scale * (top + y))
                win.trackMovement(p)
                guard let local = s.light.gridPoint else { throw Failed(description: "Grid light did not follow") }
                maxError = max(maxError, hypot(local.x - x, local.y - y))
            }
            let micros = (CACurrentMediaTime() - start) * 1_000_000 / 1800
            print("✓ Pointer at", scale, "max error", maxError, "pt, mean event processing", Int(micros), "µs")
            try require(maxError < 1.5, "Pointer misses tiles at \(scale)")
        }
        try require(s.element.number == 26 && s.pinned, "Pinned details changed while tracking light")
        s.reflections = false
        try await wait(160)
        try require(s.light.point == nil && s.light.liveCount == 0, "Reflections remain after disabling")
        s.reset()
        s.movePointer(to: s.data[1])
        try require(s.gridFocus?.number == 1 && s.marks[0].visible, "Preview lost with reflections off")
        s.movePointer(to: nil)
        try require(s.gridFocus == nil, "Disabled light left stale preview")
        s.zoom = 1
        s.reflections = true
        s.reset()
        try await wait(250)
        win.trackMovement(NSPoint(x: 457, y: 891 - 349))
        try require(s.light.gridPoint != nil, "Light did not reattach")
        win.setContentSize(NSSize(width: 1280, height: 800))
        try await expect("Stale light after resizing") { s.light.point == nil }
        win.setContentSize(NSSize(width: 1440, height: 891))
        print("✓ Light switch, pin and resize")
    }
    func checkWindow() async throws {
        try await wait(400)
        try require(s.highlighted.count == 118 && s.gridFocus == nil, "Stationary cursor triggered a preview")
        let sizes = [(1440, 891), (960, 680), (1024, 768), (1280, 800)]
        for (j, (width, height)) in sizes.enumerated() {
            win.setContentSize(NSSize(width: width, height: height))
            s.show([Page.overview, .shells, .family, .overview][j])
            s.select(s.data[26], pinned: false)
            try await wait(160)
            let l = Layout(win.frame.size)
            let y0 = l.bar + (l.content - l.legend - l.console - l.matrix) / 2
            func move(_ x: CGFloat, _ y: CGFloat) {
                win.trackMovement(NSPoint(x: l.edge + x, y: CGFloat(height) - y0 - y))
            }
            for n in 1...118 {
                let e = s.data[n]
                let r = l.rect(e.col, e.row)
                move(r.midX, r.midY)
                try require(
                    s.preview == e && s.gridFocus == e && s.element == e && !s.pinned,
                    "Hover not synchronous for \(n) at \(width)")
                move(r.maxX + l.gap / 2, r.midY)
                try require(s.gridFocus == nil, "Preview survived horizontal gutter at \(n)")
                move(r.midX, r.maxY + l.gap / 2)
                try require(s.gridFocus == nil, "Preview survived vertical gutter at \(n)")
            }
            for p in [
                CGPoint(x: l.x(4) + 3, y: l.y(1) + 7), CGPoint(x: l.board + 20, y: 180),
                CGPoint(x: l.x(9) + 8, y: l.y(9) - 1), CGPoint(x: l.x(3) + 5, y: l.y(6) + 4),
            ] {
                move(l.rect(8, 4).midX, l.rect(8, 4).midY)
                move(p.x, p.y)
                try require(s.gridFocus == nil && s.marks.allSatisfy { !$0.visible }, "Hover survived empty area")
            }
            move(l.rect(8, 4).midX, l.rect(8, 4).midY)
            win.trackMovement(NSPoint(x: -1, y: 200))
            try require(s.light.point == nil && s.gridFocus == nil, "Window exit did not clear hover")
            print("✓ \(width)×\(height), immediate entry and exit, all 118 elements and gaps")
            for i in 1...118 {
                let item = s.data[j.isMultiple(of: 2) ? i : 119 - i]
                let r = l.rect(item.col, item.row)
                try require(r.maxX <= l.board + 0.01 && r.maxY <= l.matrix + 0.01, "Cell under inspector")
                let part = [0.22, 0.50, 0.78][i % 3]
                if i % 30 == 1 { s.mode = MapMode.allCases[i / 30] }
                click(l.edge + r.minX + r.width * part, y0 + r.minY + r.height * part)
                do {
                    try await expect("\(width)×\(height) missed \(item.symbol)") { s.element == item && s.pinned }
                } catch {
                    print(
                        "Actual readout", s.element.symbol, "pin", s.pinnedElement?.symbol ?? "—", "hover",
                        s.preview?.symbol ?? "—")
                    throw error
                }
            }
            print("✓ \(width) × \(height), 118 click targets, all four maps")
            fflush(stdout)
        }
        win.setContentSize(NSSize(width: 1440, height: 891))
        s.reset()
        try await wait(240)
        win.trackMovement(NSPoint(x: 457, y: 891 - 349))
        try require(s.element.number == 26 && s.preview?.number == 26, "Pointer preview")
        click(623, 490)
        try await expect("Pin Au") { s.element.number == 79 && s.pinned }
        win.trackMovement(NSPoint(x: 900, y: 891 - 200))
        try await wait(95)
        try require(s.element.number == 79, "Lost Au while traversing other cells")
        click(673, 31)
        try await expect("Phase switch") { s.mode == .phase }
        click(584, 31)
        try await expect("Category switch") { s.mode == .category }
        click(170, 278)
        try await expect("Pause") { s.paused }
        try await wait(120)
        let start = s.orbit.time
        post(.leftMouseDown, 288, 182)
        try await wait(35)
        post(.leftMouseDragged, 357, 146)
        try await wait(35)
        post(.leftMouseUp, 357, 146)
        try await expect("Atom drag") { abs(s.orbit.yaw) > 0.5 && abs(s.orbit.pitch) > 0.3 }
        let rotation = s.orbit.yaw
        click(203, 278)
        try await expect("Expand atom") { s.expanded && s.page == .shells }
        try await wait(760)
        try require(s.orbit.yaw == rotation && s.orbit.time == start, "Changed orientation or time while paused")
        click(507, 398)
        try await wait(65)
        post(.leftMouseDown, 507, 398, 2)
        post(.leftMouseUp, 507, 398, 2)
        try await expect("Double-click reset") { s.orbit.yaw == 0 && s.orbit.pitch == 0 }
        click(1185, 625)
        try await expect("Shell isolation") { s.lockedShell != nil }
        key(53)
        try await expect("Return to pinned table") { !s.expanded && s.element.number == 79 && s.pinned }
        try await wait(470)
        s.paused = false
        try require(s.orbit.yaw == 0 && s.orbit.pitch == 0, "Rotation returned on exit")
        let before = win.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        click(1398, 31)
        try await expect("Theme") { win.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) != before }
        click(386, 844)
        try await expect("Temperature") { s.temperature > 1500 && s.temperature < 3500 }
        try await wait(140)
        let old = s.temperature
        key(124)
        try require(
            s.temperature == old + 1 && s.element.number == 79,
            "Slider stole element navigation or lost keyboard input")
        click(650, 844)
        try await expect("Temperature reset") { s.temperature == 298 }
        key(53)
        key(124)
        try require(s.element.number == 80, "Keyboard navigation after dismissing pin")
        for (n, scale) in [(118, CGFloat(0.8)), (79, CGFloat(1.2)), (26, CGFloat(1))] {
            s.zoom = scale
            try await wait(240)
            let layout = Layout(CGSize(width: win.frame.width / scale, height: win.frame.height / scale))
            let top = layout.bar + (layout.content - layout.legend - layout.console - layout.matrix) / 2
            let item = s.data[n]
            let cell = layout.rect(item.col, item.row)
            let x = (layout.edge + cell.midX) * scale
            let y = (top + cell.midY) * scale
            win.trackMovement(NSPoint(x: x, y: win.frame.height - y))
            try await expect("Preview at scale \(scale)") { s.element == item }
            click(x, y)
            try await expect("Clicked at scale \(scale)") { s.element == item && s.pinned }
            s.flipPin()
        }
        print("✓ Pointer and click match the zoomed grid at 80%, 120% and 100%")
        s.receivedMovement = true
        s.previewFamily("halogen")
        try await expect("Family preview") { s.previewCategory == "halogen" }
        win.setContentSize(NSSize(width: 1024, height: 768))
        try await expect("Resize canceled legend hover") { s.previewCategory == nil && s.highlighted.count == 118 }
        print(
            "✓ Pointer, rotation, pause, double click, expand, shell selection, Escape, theme, slider, keyboard and resizing"
        )
    }

    // Optional active-window inspection. The filter is scoped to this process.
    private func shot(_ name: String) async throws {
        guard let capture else { return }
        try await wait(570)
        let share = try await SCShareableContent.currentProcess
        guard let own = share.windows.first(where: { $0.windowID == win.windowNumber }) else {
            throw Failed(description: "Test window unavailable")
        }
        let filter = SCContentFilter(desktopIndependentWindow: own)
        let cfg = SCStreamConfiguration()
        cfg.width = Int(own.frame.width) * 2
        cfg.height = Int(own.frame.height) * 2
        cfg.showsCursor = false
        cfg.ignoreShadowsSingleWindow = true
        let img = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
        let dest = URL(fileURLWithPath: capture).appendingPathComponent(name + ".png")
        try NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: dest)
    }
    func previews() async throws {
        try await wait(300)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        try await shot("periodic-dark")
        post(.mouseMoved, 477, 374, 0)
        try await expect("Previewed Fe") { s.preview?.number == 26 && s.pinnedElement == nil }
        try await shot("periodic-hover")
        post(.mouseMoved, 1082, 448, 0)
        try await expect("Left grid") { s.gridFocus == nil && !s.marks[25].visible }
        try await shot("periodic-exit")
        click(455, 347)
        try await expect("Live pin Fe") { s.pinned && s.element.number == 26 }
        post(.mouseMoved, 550, 454, 0)
        try await shot("periodic-pinned")
        post(.mouseMoved, 1082, 448, 0)
        try await expect("Kept pinned Fe on exit") { s.gridFocus?.number == 26 && s.preview == nil }
        try await shot("periodic-lock")
        try require(s.element.number == 26 && s.pinned, "Light over other tiles broke the pin")
        click(1235, 166)
        try await expect("Native shell tab") { s.page == .shells }
        click(1340, 166)
        try await expect("Native relatives tab") { s.page == .family }
        click(1130, 166)
        try await expect("Native overview tab") { s.page == .overview }
        click(1376, 116)
        try await expect("Header pin control") { !s.pinned }
        try require(s.gridFocus == nil, "Unpin from the inspector left a focus ring")
        post(.mouseMoved, 456, 348, 0)
        try await expect("Missing pre-click preview") { s.preview?.number == 26 && !s.pinned }
        click(456, 348)
        try await expect("First click failed to confirm") { s.pinnedElement?.number == 26 && s.preview == nil }
        click(456, 348)
        try await expect("Second click did not restore hover") { !s.pinned && s.preview?.number == 26 }
        post(.mouseMoved, 421, 258, 0)
        try await expect("Empty space after unpin") { s.gridFocus == nil && !s.marks[25].visible }
        print("✓ Live reflected light, pin, unpin, empty space, all native tabs and pin button")
        post(.mouseMoved, 902, 204, 0)
        try await expect("Mouse moved over O") { s.element.number == 8 }
        key(44, "/")
        try await expect("Keyboard search") { s.searchFocused && win.firstResponder is NSTextView }
        let editor = win.firstResponder as! NSTextView
        editor.insertText("tie", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await expect("Pinyin entered") { s.query == "tie" && s.element.number == 26 }
        key(36, "\r")
        try await expect("Enter pinned search result") { s.pinned && !s.searchFocused }
        key(53)
        key(53)
        try await expect("Search cleared") { s.highlighted.count == 118 && !s.pinned }
        print("✓ Live mouse events, search field, pinyin and Enter")
        click(766, 31)
        try await expect("Electronegativity map") { s.mode == .charge }
        click(848, 31)
        try await expect("Atomic mass map") { s.mode == .mass }
        click(582, 31)
        try await expect("Categories map") { s.mode == .category }
        click(623, 490)
        try await expect("Gold") { s.element.number == 79 && s.pinned }
        click(203, 278)
        try await expect("Expanded view") { s.expanded }
        try await shot("periodic-atom")
        click(1185, 624)
        try await expect("Isolate layer") { s.lockedShell != nil }
        try await shot("periodic-shell")
        key(53)
        try await wait(450)
        NSApp.appearance = NSAppearance(named: .aqua)
        post(.mouseMoved, 656, 371, 0)
        try await wait(180)
        try await shot("periodic-light")
        win.clearTracking()
        NSApp.appearance = NSAppearance(named: .darkAqua)
        s.mode = .phase
        s.temperature = 1338
        try await shot("periodic-phase")
        s.choosePhase(.liquid)
        s.temperature = 298
        try await wait(700)
        try require(
            !s.marks[34].dim && !s.marks[79].dim && s.marks[78].phase == .solid && s.marks[78].dim,
            "Restoring room temperature under filter")
        try await shot("periodic-filter")
        s.clearFilters()
        try require(s.marks.allSatisfy { !$0.dim }, "Clearing filter left dim tiles")
        s.reset()
        s.select(s.data[118], pinned: false)
        win.setContentSize(NSSize(width: 960, height: 680))
        try await shot("periodic-compact")
        try require(s.highlighted.count == 118, "Unexpected filtering while resizing")
    }
}
