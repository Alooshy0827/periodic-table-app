import SwiftUI

// Explicit property-wrapper type works with command-line SDKs that expose
// the newer State macro without shipping its Xcode expansion plug-in.
typealias ViewState<Value> = SwiftUI.State<Value>

extension CGFloat {
    func clipped(_ minValue: CGFloat, _ maxValue: CGFloat) -> CGFloat {
        Swift.min(maxValue, Swift.max(minValue, self))
    }
}
extension Color {
    init(hex: Int) {
        self.init(
            .sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255)
    }
}

struct Palette: Equatable {
    let dark: Bool
    var ink: Color { Color(hex: dark ? 0xf8f9fd : 0x14171e) }
    var secondary: Color { Color(hex: dark ? 0xcdd4e0 : 0x384354) }
    var muted: Color { Color(hex: dark ? 0xa3afc2 : 0x516077) }
    var line: Color { (dark ? Color.white : Color.black).opacity(0.13) }
    var base: Color { Color(hex: dark ? 0x090d14 : 0xf3f6fb) }
    var accent: Color { Color(hex: dark ? 0x82d4ff : 0x085eca) }
    func rgb(_ id: String) -> Int {
        switch id {
        case "alkali-metal": dark ? 0xff9b85 : 0xaa3419
        case "alkaline-earth": dark ? 0xffcf7e : 0x865000
        case "transition-metal": dark ? 0x86c8ff : 0x1256aa
        case "post-transition": dark ? 0x73e7e1 : 0x006973
        case "metalloid": dark ? 0xbce98a : 0x496900
        case "nonmetal": dark ? 0x7af5b8 : 0x006949
        case "halogen": dark ? 0xc9afff : 0x6e2cbb
        case "noble-gas": dark ? 0xffa1de : 0xa1247f
        case "lanthanide": dark ? 0xb0b3ff : 0x443ab8
        default: dark ? 0xff9db9 : 0xb41d46
        }
    }
    func family(_ id: String) -> Color { Color(hex: rgb(id)) }
    func phase(_ phase: Phase) -> Color {
        switch phase {
        case .solid: Color(hex: dark ? 0xc3cede : 0x3f536c)
        case .gas: Color(hex: dark ? 0xffca76 : 0x995000)
        case .liquid: Color(hex: dark ? 0x56c8ff : 0x0063c5)
        case .unknown: Color(hex: dark ? 0x9ca7bb : 0x606d7c)
        }
    }
    func ramp(_ mode: MapMode, _ amount: Double) -> Color {
        let a = mode == .mass ? (dark ? 0x72f0e1 : 0x046671) : (dark ? 0x7bcaff : 0x0054bd)
        let b = mode == .mass ? (dark ? 0xe7a2ff : 0x8a229d) : (dark ? 0xff9959 : 0xb53900)
        let c = mode == .mass ? (dark ? 0x9ebcff : 0x384aae) : (dark ? 0xf1ebcf : 0x68564a)
        let t = min(1, max(0, amount))
        if t < 0.5 { return Color(hex: a).mix(with: Color(hex: c), by: t * 2) }
        return Color(hex: c).mix(with: Color(hex: b), by: t * 2 - 1)
    }
    func paint(_ item: Element, mode: MapMode, phase current: Phase) -> Color {
        switch mode {
        case .category: family(item.category)
        case .phase: phase(current)
        case .charge: item.electronegativity.map { ramp(mode, ($0 - 0.7) / 3.28) } ?? phase(.unknown)
        case .mass: ramp(mode, (item.massNumber - 1) / 293)
        }
    }
}

// One layout model drives both hit targets and drawing, including detached rows.
struct Layout: Equatable {
    var tileRadius: CGFloat { (cellW * 0.216).clipped(6, 15) }
    let w, h, edge, bar, rail, gutter, board, content, legend, console, matrix: CGFloat
    let axis, gap, cap, rowGap, cellW, cellH: CGFloat
    var compact: Bool { w < 1190 }
    var short: Bool { h < 775 }
    init(_ size: CGSize) {
        w = size.width
        h = size.height
        edge = (w * 0.016).clipped(14, 34)
        bar = (h * 0.086).clipped(62, 82)
        rail = (w * 0.248).clipped(280, 425)
        gutter = (w * 0.015).clipped(13, 28)
        board = w - edge * 2 - rail - gutter
        content = h - bar - (h * 0.021).clipped(12, 26)
        legend = (h * 0.078).clipped(48, 82)
        console = (h * 0.063).clipped(43, 66)
        matrix = min(board * 0.845, content - legend - console)
        axis = (board * 0.018).clipped(16, 26)
        gap = (board * 0.0051).clipped(3, 8)
        cap = (matrix * 0.037).clipped(19, 30)
        rowGap = (matrix * 0.021).clipped(9, 22)
        cellW = (board - axis - gap * 17) / 18
        cellH = (matrix - cap - rowGap - gap * 7) / 9
    }
    func x(_ col: Int) -> CGFloat { axis + CGFloat(col - 1) * (cellW + gap) }
    func y(_ row: Int) -> CGFloat {
        let skip = row >= 9
        return cap + CGFloat(skip ? row - 2 : row - 1) * (cellH + gap) + (skip ? rowGap - gap : 0)
    }
    func rect(_ col: Int, _ row: Int) -> CGRect {
        CGRect(x: x(col), y: y(row), width: cellW, height: cellH)
    }
    struct Slot: Hashable {
        let column: Int
        let row: Int
    }
    var matrixTop: CGFloat { bar + (content - legend - console - matrix) / 2 }
    static func scale(for size: CGSize, zoom: CGFloat) -> CGFloat {
        min(zoom, size.width / 960, size.height / 680)
    }
    // Reject the gutters explicitly. The detached series start after row 7.
    func slot(at point: CGPoint) -> Slot? {
        guard point.x >= axis, point.x < board, point.y >= cap, point.y < matrix else { return nil }
        let column = 1 + Int((point.x - axis) / (cellW + gap))
        let row =
            point.y >= y(9) ? 9 + Int((point.y - y(9)) / (cellH + gap)) : 1 + Int((point.y - cap) / (cellH + gap))
        guard row != 8, rect(column, row).contains(point) else { return nil }
        return Slot(column: column, row: row)
    }
    var hero: CGRect {
        CGRect(x: x(3), y: 0, width: x(13) - x(3) - gap, height: y(4) - cap + 1)
    }
}

// AppKit supplies the continuously blurred material behind the entire scene.
// The artwork underneath the controls is independent of the selected tab.
struct WindowMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.blendingMode = .behindWindow
        v.material = .underWindowBackground
        v.state = .active
        return v
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct Sky: View {
    let p: Palette
    let hue: Color
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        ZStack {
            if solid || contrast == .increased {
                p.base
            } else {
                WindowMaterial()
                p.base.opacity(p.dark ? 0.845 : 0.74)
                Spectrum(dark: p.dark).equatable()
                RadialGradient(
                    colors: [hue.opacity(p.dark ? 0.13 : 0.11), hue.opacity(0)],
                    center: UnitPoint(x: 0.204, y: 0.206), startRadius: 0, endRadius: 271)
                RadialGradient(
                    colors: [hue.opacity(p.dark ? 0.14 : 0.085), hue.opacity(0)],
                    center: UnitPoint(x: 0.97, y: 0.03), startRadius: 0, endRadius: 383)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// Curved bands are drawn once per size/appearance. Keep the middle of the
// periodic table quiet and place the contrast under the refracting edges.
private struct Spectrum: View, Equatable {
    let dark: Bool
    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let rect = Path(CGRect(origin: .zero, size: size))
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: x * w, y: y * h) }
            func haze(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ rgb: Int, _ a: Double) {
                let color = Color(hex: rgb)
                let g = Gradient(colors: [color.opacity(a), color.opacity(a * 0.41), color.opacity(0)])
                ctx.fill(rect, with: .radialGradient(g, center: point(x, y), startRadius: 0, endRadius: w * r))
            }
            let ice = Color(hex: dark ? 0x66e9ff : 0x149ce9)
            let blue = Color(hex: dark ? 0x278aff : 0x609aff)
            let iris = Color(hex: dark ? 0x825bff : 0x886cf7)
            let lilac = Color(hex: dark ? 0xf2c5ff : 0xf0c8ff)
            func fold(_ ridge: Path, _ body: Path, _ g: Gradient, _ a: CGPoint, _ b: CGPoint, _ intensity: Double) {
                let ink = GraphicsContext.Shading.linearGradient(g, startPoint: a, endPoint: b)
                var local = ctx
                local.opacity = intensity
                local.fill(body, with: ink)
                // Bloom along the wide lens and a fine caustic at the crest.
                local.drawLayer { layer in
                    layer.addFilter(.blur(radius: h * 0.031))
                    layer.stroke(ridge, with: ink, lineWidth: h * 0.071)
                }
                local.drawLayer { layer in
                    layer.addFilter(.blur(radius: h * 0.007))
                    layer.stroke(ridge, with: ink, lineWidth: h * 0.012)
                }
                local.stroke(ridge, with: ink, lineWidth: 1.45)
                var glint = local
                glint.opacity *= 0.28
                glint.stroke(ridge, with: .color(.white), lineWidth: 0.8)
            }
            haze(0.20, -0.04, 0.32, 0x314c93, dark ? 0.22 : 0.085)
            haze(0.71, 0.00, 0.41, 0x255ece, dark ? 0.38 : 0.14)
            haze(0.965, 0.19, 0.34, 0x784eff, dark ? 0.43 : 0.16)
            haze(1.04, 0.85, 0.34, 0x1849ab, dark ? 0.46 : 0.18)
            haze(0.24, 1.14, 0.36, 0x008ccf, dark ? 0.46 : 0.14)
            haze(0.51, 1.10, 0.38, 0x166ee8, dark ? 0.21 : 0.14)

            var ridge = Path()
            ridge.move(to: point(0.27, -0.20))
            ridge.addCurve(to: point(1.10, 0.36), control1: point(0.62, -0.12), control2: point(0.73, 0.235))
            var body = ridge
            body.addCurve(to: point(0.27, -0.20), control1: point(0.85, 0.19), control2: point(0.86, -0.41))
            fold(
                ridge, body,
                Gradient(colors: [
                    blue.opacity(0), ice.opacity(0.39), blue.opacity(0.82), iris.opacity(0.75), lilac.opacity(0.36),
                ]),
                point(0.47, -0.03), point(1.02, 0.36), dark ? 0.46 : 0.36)
            ridge = Path()
            ridge.move(to: point(0.67, -0.12))
            ridge.addCurve(to: point(1.12, 0.62), control1: point(0.945, 0.014), control2: point(0.803, 0.359))
            body = ridge
            body.addCurve(to: point(0.67, -0.12), control1: point(0.832, 0.311), control2: point(1, 0.086))
            fold(
                ridge, body,
                Gradient(colors: [ice.opacity(0.78), iris.opacity(0.49), lilac.opacity(0.43), iris.opacity(0)]),
                point(0.74, 0), point(1, 0.50), dark ? 0.48 : 0.42)

            ridge = Path()
            ridge.move(to: point(-0.15, 0.63))
            ridge.addCurve(to: point(0.76, 1.15), control1: point(0.026, 1.25), control2: point(0.54, 0.68))
            body = ridge
            body.addCurve(to: point(-0.15, 0.63), control1: point(0.61, 0.74), control2: point(0, 1.51))
            fold(
                ridge, body,
                Gradient(colors: [blue.opacity(0.3), ice.opacity(0.73), blue.opacity(0.49), iris.opacity(0.1)]),
                point(-0.02, 0.83), point(0.65, 1), dark ? 0.50 : 0.36)

            ridge = Path()
            ridge.move(to: point(0.42, 1.15))
            ridge.addCurve(to: point(1.06, 0.55), control1: point(0.65, 0.84), control2: point(0.84, 1.052))
            body = ridge
            body.addCurve(to: point(0.42, 1.15), control1: point(0.88, 1.21), control2: point(0.60, 0.84))
            fold(
                ridge, body,
                Gradient(colors: [iris.opacity(0.24), blue.opacity(0.61), ice.opacity(0.64), blue.opacity(0.05)]),
                point(0.52, 1.1), point(1, 0.64), dark ? 0.41 : 0.32)
        }
    }
}

struct PhaseDot: View {
    let value: Phase
    let color: Color
    var size: CGFloat = 7
    var body: some View {
        Group {
            switch value {
            case .solid: RoundedRectangle(cornerRadius: size * 0.22).fill(color)
            case .liquid: Image(systemName: "drop.fill").resizable().scaledToFit().foregroundStyle(color)
            case .gas: Circle().strokeBorder(color, lineWidth: 1.3)
            case .unknown: Capsule().fill(color).frame(height: 1.6)
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct SoftPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.70 : 1)
            .scaleEffect(configuration.isPressed && !reduce ? 0.966 : 1)
            .animation(reduce ? nil : .spring(response: 0.22, dampingFraction: 0.82), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

extension View {
    func place(_ rect: CGRect) -> some View {
        frame(width: rect.width, height: rect.height).position(x: rect.midX, y: rect.midY)
    }
}
