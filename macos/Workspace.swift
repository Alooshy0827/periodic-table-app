import AppKit
import SwiftUI

struct Workspace: View {
    let session: Session
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) var reduce
    var body: some View {
        GeometryReader { frame in
            let scale = Layout.scale(for: frame.size, zoom: session.zoom)
            let l = Layout(CGSize(width: frame.size.width / scale, height: frame.size.height / scale))
            let p = Palette(dark: colorScheme == .dark)
            // A transient hover should not relight and recompose the entire window.
            let backgroundFamily = session.pinnedElement?.category ?? "transition-metal"
            let hue = p.family(backgroundFamily)
            ZStack(alignment: .topLeading) {
                Sky(p: p, hue: hue)
                    .animation(reduce ? nil : .easeInOut(duration: 0.34), value: backgroundFamily)
                TopBar(session: session, p: p, l: l, scale: scale)
                HStack(spacing: l.gutter) {
                    VStack(spacing: 0) {
                        Group {
                            if session.expanded {
                                Observatory(session: session, l: l, p: p)
                                    .transition(
                                        .opacity.combined(
                                            with: .scale(scale: 0.92, anchor: UnitPoint(x: 0.25, y: 0.14))))
                            } else {
                                Board(session: session, l: l, p: p).transition(.opacity)
                            }
                        }
                        .frame(maxHeight: .infinity)
                        .animation(
                            reduce ? nil : .spring(response: 0.38, dampingFraction: 0.93), value: session.expanded)
                        Legend(session: session, p: p, l: l)
                        Console(session: session, p: p, l: l)
                    }.frame(width: l.board, height: l.content)
                    Inspector(session: session, l: l, p: p)
                }.padding(.top, l.bar).padding(.horizontal, l.edge)
            }
            .frame(width: l.w, height: l.h, alignment: .topLeading)
            .scaleEffect(scale, anchor: .topLeading)
        }
        .ignoresSafeArea()
        .onHover { inside in
            if !inside {
                session.light.move(nil)
                session.movePointer(to: nil)
                session.previewFamily(nil)
            }
        }
        .onChange(of: session.zoom) { _, _ in
            session.light.move(nil)
            session.movePointer(to: nil)
        }
    }
}

final class TableWindow: NSWindow {
    let session: Session
    private let slots: [Layout.Slot: Element]
    private var windowTracking: NSTrackingArea?
    override var canBecomeKey: Bool { true }
    init(session: Session, size: NSSize) {
        self.session = session
        slots = Dictionary(
            uniqueKeysWithValues: session.data.elements.map { (Layout.Slot(column: $0.col, row: $0.row), $0) })
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .fullSizeContentView, .closable, .resizable, .miniaturizable],
            backing: .buffered, defer: false)
        session.window = self
        title = "元素周期表"
        isReleasedWhenClosed = false
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        toolbarStyle = .unified
        let bar = NSToolbar(identifier: "PeriodicTable.Title")
        bar.displayMode = .iconOnly
        toolbar = bar
        minSize = NSSize(width: 960, height: 680)
        appearance = session.appearanceMode.override
        isOpaque = false
        backgroundColor = .clear
        acceptsMouseMovedEvents = true
        let hosting = NSHostingView(rootView: Workspace(session: session))
        hosting.sizingOptions = []
        contentView = hosting
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect, .enabledDuringMouseDrag],
            owner: self, userInfo: nil)
        hosting.addTrackingArea(area)
        windowTracking = area
        setContentSize(size)
        center()
        for name in [NSWindow.didResizeNotification, NSWindow.didMoveNotification] {
            NotificationCenter.default.addObserver(
                self, selector: #selector(geometryChanged),
                name: name, object: self)
        }
    }

    override func mouseExited(with event: NSEvent) {
        if event.trackingArea === windowTracking { clearTracking() } else { super.mouseExited(with: event) }
    }
    private var initialPointer: NSPoint?
    @objc private func geometryChanged() {
        initialPointer = NSEvent.mouseLocation
        clearTracking()
    }
    func clearTracking() {
        session.receivedMovement = false
        session.light.move(nil)
        session.movePointer(to: nil)
        session.previewFamily(nil)
        session.hotShell = nil
    }
    override func becomeKey() {
        geometryChanged()
        super.becomeKey()
    }
    override func resignKey() {
        geometryChanged()
        super.resignKey()
    }

    // Geometry changes can synthesize enter events without any pointer motion.
    // Only explicit mouse movement should cause a preview or change the inspector.
    func trackMovement(_ point: NSPoint) {
        guard !inLiveResize else { return }
        guard CGRect(origin: .zero, size: frame.size).contains(point) else {
            clearTracking()
            return
        }
        if let initialPointer {
            let screenPoint = convertPoint(toScreen: point)
            if hypot(screenPoint.x - initialPointer.x, screenPoint.y - initialPointer.y) < 1 { return }
        }
        initialPointer = nil
        session.receivedMovement = true
        if session.reflections { session.light.move(point) }
        session.movePointer(to: element(at: point))
    }
    private var pressedOnBoard = false
    private func element(at point: NSPoint) -> Element? {
        guard !session.expanded else { return nil }
        let scale = Layout.scale(for: frame.size, zoom: session.zoom)
        let layout = Layout(CGSize(width: frame.width / scale, height: frame.height / scale))
        let position = NSPoint(
            x: point.x / scale - layout.edge, y: (frame.height - point.y) / scale - layout.matrixTop)
        return layout.slot(at: position).flatMap { slots[$0] }
    }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .mouseMoved && isKeyWindow { trackMovement(event.locationInWindow) }
        if event.type == .leftMouseDown {
            session.scrubbing = false
            pressedOnBoard = element(at: event.locationInWindow) != nil
            // The native button handles confirmation on release. Changing the
            // view hierarchy during mouse-down can interrupt click tracking.
            if !pressedOnBoard { session.movePointer(to: nil) }
            if session.reflections { session.light.move(event.locationInWindow, press: true) }
        } else if event.type == .leftMouseDragged || event.type == .leftMouseUp {
            if event.type == .leftMouseUp && pressedOnBoard {
                pressedOnBoard = false
                super.sendEvent(event)
                trackMovement(event.locationInWindow)
                return
            }
            if pressedOnBoard {
                trackMovement(event.locationInWindow)
            } else if session.reflections {
                session.light.move(event.locationInWindow)
            }
        }
        if event.type == .keyDown { session.light.move(nil) }
        if event.type == .keyDown, handleKey(event) { return }
        super.sendEvent(event)
    }

    func handleKey(_ event: NSEvent) -> Bool {
        let code = event.keyCode
        let flags = event.modifierFlags
        if !flags.intersection([.command, .option, .control]).isEmpty { return false }
        if let text = firstResponder as? NSTextView, text.hasMarkedText() { return false }
        if code == 53 {
            session.escape()
            return true
        }
        if session.searchFocused {
            guard !session.query.isEmpty else { return false }
            if code == 125 || code == 126 {
                session.cycleSearch(code == 125 ? 1 : -1)
                return true
            }
            if code == 36 || code == 76 {
                session.submitSearch()
                return true
            }
            return false
        }
        if event.charactersIgnoringModifiers == "/" {
            session.focusSearch()
            return true
        }
        if session.scrubbing {
            let step = flags.contains(.shift) ? 10 : 1
            switch code {
            case 123, 125: session.temperature = max(0, session.temperature - step)
            case 124, 126: session.temperature = min(6000, session.temperature + step)
            case 115: session.temperature = 0
            case 119: session.temperature = 6000
            default: return false
            }
            return true
        }
        switch code {
        case 123: session.navigate(.left)
        case 124: session.navigate(.right)
        case 125: session.navigate(.down)
        case 126: session.navigate(.up)
        case 115: session.navigate(.start)
        case 119: session.navigate(.end)
        case 49, 36, 76:
            if NSApp.isFullKeyboardAccessEnabled { return false }
            if !event.isARepeat { session.flipPin() }
        default: return false
        }
        return true
    }
}
