import SwiftUI

struct AtomScene: View {
    let session: Session
    let p: Palette
    @Environment(\.accessibilityReduceMotion) var reduce
    var body: some View {
        let e = session.element
        let playing = !session.paused && (!reduce || session.allowMotion)
        Group {
            if AtomRenderer.shared != nil {
                AtomCanvas(
                    motion: session.orbit, element: e, color: p.rgb(e.category), light: !p.dark, playing: playing,
                    reduced: reduce, focus: session.activeShell, pulse: session.pulse, reset: session.camera
                )
                .equatable()
                .accessibilityLabel("\(e.nameZh)电子层立体示意图，拖动旋转，双击复位")
                .onHover { inside in session.hint = inside ? "拖动旋转原子   ·   双击复位" : "" }
            } else {
                ShellPlot(item: e, selected: session.activeShell, tint: p.family(e.category), p: p).aspectRatio(
                    1, contentMode: .fit)
            }
        }.onChange(of: reduce) { _, _ in session.allowMotion = false }
    }
}

struct LensButton: View {
    let icon, label: String
    let p: Palette
    var small = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: small ? 9 : 11, weight: .semibold))
                .foregroundStyle(p.secondary)
                .frame(width: small ? 22 : 27, height: small ? 22 : 27)
                .glassEffect(.regular.interactive(), in: .circle)
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
}

struct PlayControl: View {
    let session: Session
    let p: Palette
    var small = false
    @Environment(\.accessibilityReduceMotion) var reduce
    var body: some View {
        let playing = !session.paused && (!reduce || session.allowMotion)
        LensButton(
            icon: playing ? "pause.fill" : "play.fill", label: playing ? "暂停原子动画" : "播放原子动画", p: p, small: small
        ) {
            if reduce { session.allowMotion = !playing }
            session.paused = playing
        }
        .accessibilityIdentifier("motion")
        .disabled(AtomRenderer.shared == nil)
    }
}

// A deliberate change of workspace. Neither a floating window nor a new app.
struct Observatory: View {
    let session: Session
    let l: Layout
    let p: Palette
    @Environment(\.accessibilityReduceMotion) var reduce
    private var e: Element { session.element }
    private var hue: Color { p.family(e.category) }

    private func next(_ step: Int) -> some View {
        let target = session.neighbor(step)
        let back = step < 0
        return Button {
            if let target { session.select(target, pinned: session.pinned, animate: true) }
        } label: {
            HStack(spacing: 8) {
                if back { Image(systemName: "chevron.left") }
                Text(target?.symbol ?? "—").font(.system(size: 16, weight: .semibold)).frame(width: 33)
                if !back { Image(systemName: "chevron.right") }
            }.font(.system(size: 12, weight: .semibold)).frame(width: 73, height: 41)
                .foregroundStyle(target == nil ? p.muted : p.ink)
        }.buttonStyle(SoftPress()).disabled(target == nil)
            .accessibilityLabel((back ? "上一个元素" : "下一个元素") + (target?.nameZh ?? ""))
    }

    private var dock: some View {
        let playing = !session.paused && (!reduce || session.allowMotion)
        return HStack(spacing: 4) {
            next(-1)
            Divider().frame(height: 17)
            Button {
                if reduce { session.allowMotion = !playing }
                session.paused = playing
            } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill").frame(width: 38, height: 39)
            }.buttonStyle(SoftPress()).accessibilityLabel(playing ? "暂停" : "继续")
            Button {
                session.camera += 1
            } label: {
                Image(systemName: "arrow.counterclockwise").frame(width: 38, height: 39)
            }.buttonStyle(SoftPress()).accessibilityLabel("复位视角")
            Divider().frame(height: 17)
            next(1)
        }
        .font(.system(size: 15, weight: .medium)).foregroundStyle(p.ink)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .clearGlass(session)
    }

    var body: some View {
        let small = l.matrix < 525
        let tall = l.matrix - (small ? 56 : 69)
        ZStack {
            RadialGradient(
                colors: [hue.opacity(p.dark ? 0.17 : 0.08), hue.opacity(0)], center: .center, startRadius: 0,
                endRadius: tall * 0.58
            )
            .allowsHitTesting(false)
            AtomScene(session: session, p: p)
                .frame(width: min(l.board, tall * 1.38), height: tall)
                .offset(y: small ? -18 : -22)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(e.symbol).font(.system(size: small ? 43 : 56, weight: .semibold))
                                .tracking(-1.9).foregroundStyle(hue)
                            Text(e.nameZh).font(.system(size: small ? 20 : 25, weight: .semibold))
                        }
                        Text("\(e.number)   ·   \(e.nameEn)").font(.system(size: small ? 12 : 15, weight: .medium))
                            .foregroundStyle(p.secondary)
                        if let i = session.activeShell, e.shells.indices.contains(i) {
                            let letter = ["K", "L", "M", "N", "O", "P", "Q"][i]
                            Text("\(letter) 层  ·  \(e.shells[i]) 个电子")
                                .font(.system(size: 14, weight: .medium)).foregroundStyle(hue)
                        }
                    }.allowsHitTesting(false)
                    Spacer()
                    Button {
                        session.toggleFocus()
                    } label: {
                        Label("返回周期表", systemImage: "arrow.down.right.and.arrow.up.left")
                            .font(.system(size: 13, weight: .medium))
                            .padding(.horizontal, 15).frame(height: 36)
                            .glassEffect(.regular.interactive(), in: .capsule)
                    }.buttonStyle(.plain).accessibilityIdentifier("collapse")
                }
                Spacer()
                dock.frame(maxWidth: .infinity)
            }.foregroundStyle(p.ink).padding(.horizontal, 14).padding(.top, 8)
        }
        .frame(width: l.board, height: l.matrix)
    }
}
