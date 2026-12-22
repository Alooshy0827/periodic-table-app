import AppKit
import SwiftUI

// One source per window. Moving across a single cell only moves gradient layers,
// without publishing coordinates to the 118 buttons or their text.
@MainActor final class PointerLight {
    private let surfaces = NSHashTable<LightSurface>.weakObjects()
    let cells: [(Int, Int)]
    private(set) var point: NSPoint?
    init(_ elements: [Element]) {
        cells = elements.map { ($0.col, $0.row) } + [(3, 6), (3, 7)]
    }
    func attach(_ surface: LightSurface) {
        surfaces.add(surface)
        surface.follow(point)
    }
    func remove(_ surface: LightSurface) { surfaces.remove(surface) }
    func move(_ next: NSPoint?, press: Bool = false) {
        guard press || point != next else { return }
        point = next
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for surface in surfaces.allObjects { surface.follow(next, press: press) }
        CATransaction.commit()
    }
    #if VERIFY
    var gridIsDark: Bool? { surfaces.allObjects.first(where: { $0.kind.isGrid && $0.window != nil })?.dark }
    var gridPoint: CGPoint? { surfaces.allObjects.first(where: { $0.kind.isGrid && $0.window != nil })?.localPoint }
    var liveCount: Int { surfaces.allObjects.filter { $0.window != nil }.count }
    #endif
}

enum LightShape: Equatable {
    case grid(Layout)
    case pane(CGFloat)
    var isGrid: Bool {
        if case .grid = self { return true }
        return false
    }
}

struct Lighting: NSViewRepresentable {
    let source: PointerLight
    let kind: LightShape
    let dark: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeNSView(context: Context) -> LightSurface {
        let view = LightSurface(frame: .zero)
        view.source = source
        return view
    }
    func updateNSView(_ view: LightSurface, context: Context) {
        view.configure(kind: kind, dark: dark, reduce: reduce)
    }
    static func dismantleNSView(_ view: LightSurface, coordinator: ()) {
        view.source?.remove(view)
    }
}

final class LightSurface: NSView {
    weak var source: PointerLight?
    private(set) var kind = LightShape.pane(0)
    private(set) var localPoint: CGPoint?
    fileprivate private(set) var dark = false
    private var reduce = false
    private var previous = CGSize.zero
    private var range: CGFloat = 150
    private let field = CALayer()
    private let halo = CAGradientLayer()
    private let edge = CAGradientLayer()
    // A diffuse reflection traces the outside of the glass as the light
    // sweeps the board. It is clipped only to the lip, never the labels.
    private let reflection = CAGradientLayer()
    private let rim = CALayer()
    private let rimClip = CAShapeLayer()
    private let bloom = CAGradientLayer()
    private let faceClip = CAShapeLayer()
    private let edgeClip = CAShapeLayer()
    private let bloomClip = CAShapeLayer()
    private let faces = CALayer()
    private let edges = CALayer()
    private let glints = CALayer()

    override var isOpaque: Bool { false }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { false }
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setAccessibilityElement(false)
        layer?.addSublayer(field)
        field.opacity = 0
        for (group, light, cut) in [(faces, halo, faceClip), (glints, bloom, bloomClip), (edges, edge, edgeClip)] {
            field.addSublayer(group)
            group.mask = cut
            cut.fillColor = nil
            cut.strokeColor = NSColor.white.cgColor
            group.addSublayer(light)
            light.type = .radial
            light.startPoint = CGPoint(x: 0.5, y: 0.5)
            light.endPoint = CGPoint(x: 1, y: 1)
        }
        layer?.addSublayer(rim)
        rim.addSublayer(reflection)
        rim.mask = rimClip
        rimClip.fillColor = nil
        rimClip.strokeColor = NSColor.white.cgColor
        rimClip.lineWidth = 1.5
        reflection.type = .radial
        reflection.startPoint = CGPoint(x: 0.5, y: 0.5)
        reflection.endPoint = CGPoint(x: 1, y: 1)
        rim.opacity = 0
        faceClip.fillColor = NSColor.white.cgColor
        faceClip.strokeColor = nil
    }
    required init?(coder: NSCoder) { fatalError("Programmatic view") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { source?.remove(self) } else { source?.attach(self) }
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        previous = .zero
        needsLayout = true
    }
    func configure(kind: LightShape, dark: Bool, reduce: Bool) {
        guard self.kind != kind || self.dark != dark || self.reduce != reduce else { return }
        self.kind = kind
        self.dark = dark
        self.reduce = reduce
        previous = .zero
        needsLayout = true
    }
    private func c(_ rgb: Int, _ a: CGFloat) -> CGColor {
        NSColor(
            srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: a
        ).cgColor
    }
    override func layout() {
        super.layout()
        guard bounds.width > 1, bounds.height > 1, previous != bounds.size else { return }
        previous = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let path = CGMutablePath()
        switch kind {
        case .grid(let l):
            range = (l.cellW * 3.03).clipped(104, 215)
            for (col, row) in source?.cells ?? [] {
                let r = l.rect(col, row)
                let corner = col == 3 && (row == 6 || row == 7) ? l.cellW * 0.17 : l.tileRadius
                let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
                path.addPath(shape.inset(by: 0.66).path(in: r).cgPath)
            }
        case .pane(let radius):
            range = min(230, max(88, bounds.height * 2.9))
            let shape = RoundedRectangle(
                cornerRadius: min(radius, min(bounds.width, bounds.height) / 2), style: .continuous)
            path.addPath(shape.inset(by: 0.8).path(in: bounds).cgPath)
        }

        let grid = kind.isGrid
        let pixel = window?.backingScaleFactor ?? 2
        field.frame = bounds
        rim.isHidden = grid || reduce
        rim.frame = bounds
        rimClip.frame = bounds
        rimClip.path = grid ? nil : path
        rimClip.contentsScale = pixel
        reflection.contentsScale = pixel
        let extent = max(65, min(225, max(bounds.width, bounds.height) * 0.36))
        reflection.bounds = CGRect(x: 0, y: 0, width: extent * 2, height: extent * 2)
        reflection.colors = [
            c(0xffffff, dark ? 0.83 : 0.98), c(dark ? 0xb2eeff : 0x43b5ff, 0.47),
            c(0x858bff, 0),
        ]
        reflection.locations = [0, 0.42, 1]
        for group in [faces, edges, glints] { group.frame = bounds }
        for cut in [faceClip, edgeClip, bloomClip] {
            cut.frame = bounds
            cut.contentsScale = pixel
            cut.path = path
        }
        edgeClip.lineWidth = grid ? 1.6 : 1.65
        bloomClip.lineWidth = grid ? 5 : 6
        for (gradient, radius) in [(halo, range * 0.94), (edge, range), (bloom, range * 0.81)] {
            gradient.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
            gradient.contentsScale = pixel
        }
        halo.locations = [0, 0.18, 0.54, 1]
        edge.locations = [0, 0.26, 0.52, 0.78, 1]
        bloom.locations = [0, 0.46, 1]
        if dark {
            halo.colors = [
                c(0xf1fdff, grid ? 0.19 : 0.089), c(0xcdedff, grid ? 0.13 : 0.062),
                c(0x78cfff, grid ? 0.055 : 0.023), c(0x89afff, 0),
            ]
            edge.colors = [c(0xffffff, 1), c(0xf5fcff, 0.98), c(0xb8edff, 0.69), c(0x99b6ff, 0.23), c(0x90bcff, 0)]
            bloom.colors = [c(0xc4ecff, 0.23), c(0x87d9ff, 0.105), c(0x78adff, 0)]
        } else {
            halo.colors = [c(0xffffff, 0.24), c(0x72c3ff, 0.21), c(0x6bb9ff, 0.09), c(0x8ea3fc, 0)]
            edge.colors = [c(0xffffff, 1), c(0x0c6ed9, 0.99), c(0x3e83fa, 0.78), c(0x6564ff, 0.34), c(0x719bff, 0)]
            bloom.colors = [c(0x36b6ff, 0.25), c(0x82bbff, 0.11), c(0x83baff, 0)]
        }
        follow(source?.point)
    }

    func follow(_ point: NSPoint?, press: Bool = false) {
        guard window != nil else { return }
        if !kind.isGrid && !reduce, let window {
            if let point {
                let u = (point.x / max(1, window.frame.width)).clipped(0, 1)
                let v = (1 - point.y / max(1, window.frame.height)).clipped(0, 1)
                if bounds.height > bounds.width {
                    reflection.position = CGPoint(
                        x: (u - 0.5) * bounds.width * 0.12,
                        y: bounds.height * v)
                } else {
                    reflection.position = CGPoint(
                        x: bounds.width * u,
                        y: bounds.height * (bounds.width < 80 ? 0.5 : 1 - v))
                }
            }
            transition(point == nil ? 0 : 1, on: rim)
        }
        let pos = point.map { convert($0, from: nil) }
        localPoint = pos
        let region = kind.isGrid ? bounds : bounds.insetBy(dx: -range, dy: -range)
        guard let pos, region.contains(pos) else {
            transition(0, on: field)
            return
        }
        // Rim, falloff and the caustic edge use the same point in window space.
        edge.position = pos
        bloom.position = pos
        halo.position = CGPoint(x: pos.x - range * 0.028, y: pos.y - range * 0.04)
        transition(1, on: field)
        if press && !reduce && bounds.contains(pos) {
            let flash = CAKeyframeAnimation(keyPath: "transform.scale")
            flash.values = [0.7, 1.52, 1]
            flash.keyTimes = [0, 0.47, 1]
            flash.duration = 0.49
            flash.timingFunctions = [
                CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut),
            ]
            bloom.add(flash, forKey: "caustic")
            edge.add(flash, forKey: "caustic")
        }
    }
    private func transition(_ value: Float, on field: CALayer) {
        guard field.opacity != value else { return }
        let now = field.presentation()?.opacity ?? field.opacity
        field.opacity = value
        field.removeAnimation(forKey: "fade")
        guard !reduce && !kind.isGrid else { return }
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = now
        a.toValue = value
        a.timingFunction = CAMediaTimingFunction(name: .easeOut)
        a.duration = value == 0 ? 0.20 : 0.065
        field.add(a, forKey: "fade")
    }
}

struct Reflections: ViewModifier {
    let session: Session
    let kind: LightShape
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        content.overlay {
            if session.reflections && !solid && contrast != .increased {
                Lighting(source: session.light, kind: kind, dark: colorScheme == .dark)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}

// The tint belongs behind the lettering. Clear system glass refracts the scene
// below it, while a thin highlight describes its thickness at rest.
struct GlassFinish: ViewModifier {
    let session: Session
    let radius: CGFloat
    let interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = colorScheme == .dark
        let pane = radius < 100
        let simple = solid || contrast == .increased
        let glass: Glass = simple ? .regular : .clear
        let rim = Gradient(stops: [
            .init(color: .white.opacity(dark ? 0.58 : 0.94), location: 0),
            .init(color: .white.opacity(0.12), location: 0.24),
            .init(color: .white.opacity(0.035), location: 0.51),
            .init(color: .white.opacity(0.18), location: 0.78),
            .init(color: .white.opacity(dark ? 0.44 : 0.89), location: 1),
        ])
        let base = Palette(dark: dark).base
        content
            .background {
                if simple {
                    shape.fill(base)
                } else {
                    shape.fill(
                        LinearGradient(
                            colors: [
                                base.opacity(pane ? 0.21 : 0.09), base.opacity(pane ? 0.37 : 0.14),
                                base.opacity(pane ? 0.28 : 0.10),
                            ],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
            .glassEffect(interactive ? glass.interactive() : glass, in: shape)
            .overlay {
                if !simple {
                    shape.strokeBorder(
                        LinearGradient(gradient: rim, startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 0.85
                    ).allowsHitTesting(false)
                }
            }
            .modifier(Reflections(session: session, kind: .pane(radius)))
    }
}
extension View {
    func clearGlass(_ session: Session, radius: CGFloat = 500, interactive: Bool = false) -> some View {
        modifier(GlassFinish(session: session, radius: radius, interactive: interactive))
    }
}
