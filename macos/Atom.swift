import MetalKit
import SwiftUI

private typealias Vec = SIMD4<Float>

@MainActor final class AtomRenderer {
    static let shared: AtomRenderer? = {
        do { return try AtomRenderer() } catch {
            NSLog("Atom rendering unavailable: %@", String(describing: error))
            return nil
        }
    }()
    let device: MTLDevice
    let pipeline: MTLRenderPipelineState
    let queue: MTLCommandQueue

    init() throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue() else {
            throw CocoaError(.featureUnsupported)
        }
        device = gpu
        self.queue = queue
        let code = try String(contentsOf: Resource.url("Atom.metal"), encoding: .utf8)
        let lib = try gpu.makeLibrary(source: code, options: nil)
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "atomVertex")
        d.fragmentFunction = lib.makeFunction(name: "atomFragment")
        let target = d.colorAttachments[0]!
        target.pixelFormat = .bgra8Unorm
        target.isBlendingEnabled = true
        target.sourceRGBBlendFactor = .one
        target.sourceAlphaBlendFactor = .one
        target.destinationRGBBlendFactor = .oneMinusSourceAlpha
        target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        pipeline = try gpu.makeRenderPipelineState(descriptor: d)
    }
}

// Both sizes of the atom can coexist during a transition. Sharing one clock
// keeps the viewpoint, spin and electrons continuous as the user zooms.
@MainActor final class OrbitMotion: Equatable {
    nonisolated static func == (lhs: OrbitMotion, rhs: OrbitMotion) -> Bool { lhs === rhs }
    var yaw: Float = 0, pitch: Float = 0, time: Float = 0
    var speed = SIMD2<Float>.zero
    var previous: CFTimeInterval = 0
    func reset() {
        yaw = 0
        pitch = 0
        speed = .zero
    }
    func advance(at now: CFTimeInterval, playing: Bool, dragging: Bool) -> Float {
        let dt = Float(previous == 0 ? 0 : min(0.05, max(0, now - previous)))
        previous = now
        guard playing else { return dt }
        time += dt
        if !dragging && simd_length(speed) > 0.015 {
            let decay = exp(-dt * 5.2)
            let angle = speed * ((1 - decay) / 5.2)
            yaw += angle.x
            pitch += angle.y
            speed *= decay
        }
        return dt
    }
}

struct AtomCanvas: NSViewRepresentable, Equatable {
    let motion: OrbitMotion
    let element: Element
    let color: Int
    let light: Bool
    let playing: Bool
    let reduced: Bool
    let focus: Int?
    let pulse: Int
    let reset: Int
    func makeNSView(context: Context) -> OrbitView {
        OrbitView(input: self)
    }
    func updateNSView(_ view: OrbitView, context: Context) { view.update(self) }
    static func dismantleNSView(_ view: OrbitView, coordinator: ()) {
        view.isPaused = true
        view.delegate = nil
    }
}

final class OrbitView: MTKView, MTKViewDelegate {
    private var input: AtomCanvas
    private var pulse: Float = 0
    private var motion: OrbitMotion { input.motion }
    private var speed: SIMD2<Float> {
        get { motion.speed }
        set { motion.speed = newValue }
    }
    private var drag: (position: NSPoint, time: TimeInterval)?
    // Two consecutive float4 values per instance, matching Atom.metal.
    private struct Sprite {
        let position: Vec
        let info: Vec
    }
    private var particles = [Sprite]()
    private var uniforms = [Vec]()
    private var pendingResize = false
    private var core = [Vec]()
    private let renderer: AtomRenderer?
    private let dust: [Vec] = {
        var seed: UInt64 = 48271
        func random() -> Float {
            seed = seed * 48271 % 2_147_483_647
            return Float(Double(seed) / 2_147_483_647)
        }
        return (0..<159).map { _ in
            let a = random() * 6.283185
            let r = random() * 1.15 + 0.19
            return Vec(r * cos(a) * 1.12, r * sin(a) * 0.9, random(), 0.28 + random() * 0.71)
        }
    }()

    init(input: AtomCanvas) {
        self.input = input
        renderer = AtomRenderer.shared
        super.init(frame: .zero, device: renderer?.device)
        isPaused = true
        preferredFramesPerSecond = 30
        layer?.isOpaque = false
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        colorPixelFormat = .bgra8Unorm
        delegate = self
        configureCore()
        particles.reserveCapacity(max(dust.count, 118 + 32))
        uniforms.reserveCapacity(3 + 2 * 7)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("电子层立体示意图")
    }
    required init(coder: NSCoder) { fatalError("No storyboard") }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(
            self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        if let window {
            NotificationCenter.default.addObserver(
                self, selector: #selector(resume),
                name: NSWindow.didChangeOcclusionStateNotification, object: window)
        }
        resume()
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            motion.reset()
            drag = nil
            refresh()
            return
        }
        drag = (event.locationInWindow, event.timestamp)
        speed = .zero
        NSCursor.closedHand.set()
        refresh()
    }
    override func mouseDragged(with event: NSEvent) {
        guard let old = drag else { return }
        let pos = event.locationInWindow
        let dx = Float((pos.x - old.position.x) / max(1, bounds.width)) * 3.6
        let dy = Float((pos.y - old.position.y) / max(1, bounds.height)) * 3.6
        motion.yaw += dx
        motion.pitch -= dy
        let dt = Float(max(event.timestamp - old.time, 0.006))
        speed = speed * 0.46 + SIMD2(dx, -dy) * (0.54 / dt)
        drag = (pos, event.timestamp)
        refresh()
    }
    override func mouseUp(with event: NSEvent) {
        guard let old = drag else { return }
        if !input.playing || input.reduced || event.timestamp - old.time > 0.07 {
            speed = .zero
        } else {
            speed *= min(1, 4 / max(0.01, simd_length(speed)))
        }
        drag = nil
        window?.invalidateCursorRects(for: self)
        refresh()
    }
    private func configureCore() {
        let z = input.element.number
        if z == 1 {
            core = [Vec(0, 0, 0, 0.132)]
            return
        }
        let count = min(32, Int(sqrt(Float(z)) * 3.8) + 4)
        let scale = min(0.151, 0.098 + Float(z) * 0.0021)
        let radius = scale * (0.32 + 1.16 / sqrt(Float(count)))
        core = (0..<count).map { i in
            let y = Float(i * 2 + 1) / Float(count) - 1
            let a = Float(i) * 2.39996323
            let r = sqrt(1 - y * y)
            return Vec(r * cos(a) * scale, y * scale, r * sin(a) * scale, radius)
        }
    }
    func update(_ value: AtomCanvas) {
        guard input != value else { return }
        let changed = input.element != value.element
        if input.reset != value.reset { motion.reset() }
        if value.pulse != input.pulse && value.playing && !value.reduced { pulse = 1 }
        if !value.playing || value.reduced {
            pulse = 0
            speed = .zero
        }
        input = value
        if changed { configureCore() }
        refresh()
    }
    @objc private func resume() {
        motion.previous = 0
        refresh()
    }
    private func refresh() {
        let visible = window?.occlusionState.contains(.visible) == true
        let fast = drag != nil || simd_length(speed) > 0.02 || pulse > 0
        let rate = fast ? 60 : 30
        if preferredFramesPerSecond != rate { preferredFramesPerSecond = rate }
        let pause = !input.playing || !visible || renderer == nil
        if isPaused != pause { isPaused = pause }
        if pause && visible && renderer != nil { draw() }
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        guard isPaused, !pendingResize, size.width > 1 else { return }
        pendingResize = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pendingResize = false
            if self.isPaused && self.window?.occlusionState.contains(.visible) == true { self.draw() }
        }
    }
    func draw(in view: MTKView) {
        guard let renderer, let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
            let buffer = renderer.queue.makeCommandBuffer(),
            let cmd = buffer.makeRenderCommandEncoder(descriptor: pass)
        else { return }
        let dt = motion.advance(at: CACurrentMediaTime(), playing: input.playing, dragging: drag != nil)
        let time = motion.time
        let yaw = motion.yaw
        let pitch = motion.pitch
        pulse = max(0, pulse - 1.72 * dt)
        if preferredFramesPerSecond == 60 && pulse == 0 && drag == nil && simd_length(speed) < 0.02 {
            preferredFramesPerSecond = 30
        }
        let width = Float(drawableSize.width)
        let height = Float(drawableSize.height)
        let shells = input.element.shells
        let tint = input.color
        let yaw0 = yaw + 0.082 * sin(time * 0.21)
        let pitch0 = pitch + 0.07 * sin(time * 0.29)
        let cy = cos(yaw0)
        let sy = sin(yaw0)
        let cx = cos(pitch0)
        let sx = sin(pitch0)
        func project(_ x: Float, _ y: Float, _ z: Float, _ w: Float) -> Vec {
            let depth = z * cy - x * sy
            return Vec(x * cy + z * sy, y * cx - depth * sx, y * sx + depth * cx, w)
        }
        let angles: [Float] = [32, -47, 67, -76, -5, -32, 8]
        let tilts: [Float] = [0.355, 0.34, 0.48, 0.63, 0.65, 0.52, 0.7]
        let mask = Float(input.focus ?? -1)
        uniforms.removeAll(keepingCapacity: true)
        uniforms.append(.zero)
        uniforms.append(
            Vec(
                Float((tint >> 16) & 255) / 255, Float((tint >> 8) & 255) / 255, Float(tint & 255) / 255,
                input.light ? 1 : 0))
        uniforms.append(Vec(time, pulse, mask, Float(shells.count)))
        var radius = min(width * 0.46, height * 0.582)
        for (i, count) in shells.enumerated() {
            let outer = shells.count - i - 1
            let r = shells.count == 1 ? 0.94 : 1 - 0.54 * Float(outer) / Float(shells.count - 1)
            let theta = angles[outer] * Float.pi / 180
            let c = cos(theta)
            let s = sin(theta)
            let tilt = tilts[outer]
            let dir: Float = i.isMultiple(of: 2) ? 1 : -1
            let start = time * dir * (0.32 + 0.16 / r) + Float(i) * 0.86 + 0.45
            let a = project(r * c, r * s, 0, Float(count) * dir)
            let b = project(-r * s * tilt, r * c * tilt, r * sqrt(1 - tilt * tilt), start)
            uniforms.append(a)
            uniforms.append(b)
            radius = min(
                radius, width * 0.439 / max(0.001, hypot(a.x, b.x)), height * 0.427 / max(0.001, hypot(a.y, b.y)))
        }
        uniforms[0] = Vec(2 * radius / width, 2 * radius / height, 0, 0)
        cmd.setRenderPipelineState(renderer.pipeline)
        uniforms.withUnsafeBytes { bytes in
            cmd.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
            cmd.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        // Metal limits each setVertexBytes call to 4096 bytes. Split at 112 sprites.
        func submit(_ stage: Int32, _ vertices: Int = 4, _ instances: Int = 1) {
            var kind = stage
            cmd.setVertexBytes(&kind, length: 4, index: 1)
            cmd.setFragmentBytes(&kind, length: 4, index: 1)
            if stage == 2 {
                particles.withUnsafeBytes { bytes in
                    var offset = 0
                    while offset < bytes.count {
                        let stride = MemoryLayout<Sprite>.stride
                        let count = min(112 * stride, bytes.count - offset)
                        cmd.setVertexBytes(bytes.baseAddress!.advanced(by: offset), length: count, index: 2)
                        cmd.drawPrimitives(
                            type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count / stride)
                        offset += count
                    }
                }
                particles.removeAll(keepingCapacity: true)
            } else {
                var zero = Vec.zero
                cmd.setVertexBytes(&zero, length: 16, index: 2)
                cmd.drawPrimitives(
                    type: .triangleStrip, vertexStart: 0, vertexCount: vertices, instanceCount: instances)
            }
        }
        submit(0)
        for d in dust {
            particles.append(
                Sprite(
                    position: Vec(d.x, d.y, 0, d.w * 0.009),
                    info: Vec(0, (0.13 + d.z * 0.5) * (0.76 + 0.24 * sin(time * 0.81 + d.z * 9)), 0, 0)))
        }
        submit(2)
        submit(1, 290, shells.count)

        let rotation = time * 0.19
        let rotationCos = cos(rotation)
        let rotationSin = sin(rotation)
        for (i, particle) in core.enumerated() {
            let x = particle.x * rotationCos + particle.z * rotationSin
            let z = particle.z * rotationCos - particle.x * rotationSin
            let v = project(x, particle.y, z, particle.w * (1 + pulse * 0.10))
            particles.append(Sprite(position: v, info: Vec(i % 3 == 1 ? 3 : 2, mask < 0 ? 1 : 0.58, v.z, 0)))
        }
        for (i, count) in shells.enumerated() {
            let a = uniforms[3 + 2 * i]
            let b = uniforms[4 + 2 * i]
            let focused = input.focus == nil || input.focus == i
            let outer = i == shells.count - 1 || input.focus == i
            for j in 0..<count {
                let t = b.w + Float(j) * 2 * Float.pi / Float(count)
                var point = a * cos(t) + b * sin(t)
                point.w = (outer ? 0.245 : count > 15 ? 0.101 : 0.145) * (1 + point.z * 0.39)
                let strength: Float = focused ? min(1, 0.96 + point.z * 0.40) : 0.13
                particles.append(Sprite(position: point, info: Vec(1, strength, point.z, 0)))
            }
        }
        particles.sort { $0.position.z < $1.position.z }
        submit(2)
        cmd.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}
