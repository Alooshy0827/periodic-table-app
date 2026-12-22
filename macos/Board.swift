import SwiftUI

struct Board: View {
    let session: Session
    let l: Layout
    let p: Palette
    @Environment(\.accessibilityReduceMotion) var reduce

    private var labelSize: CGFloat { (l.cellW * 0.235).clipped(10, 15) }
    private func axis(_ n: Int, active: Bool) -> some View {
        Text(String(n)).font(.system(size: labelSize, weight: active ? .bold : .medium, design: .rounded))
            .foregroundStyle(active ? p.family(session.element.category) : p.muted)
            .accessibilityHidden(true)
    }
    private func series(_ index: Int) -> some View {
        let id = index == 0 ? "lanthanide" : "actinide"
        let c = p.family(id)
        let family = session.data.category(id)
        let selected = session.category == id
        return Group {
            Button {
                session.chooseFamily(id)
            } label: {
                VStack(spacing: 4) {
                    Text(index == 0 ? "57–71" : "89–103").font(
                        .system(size: l.cellW * 0.205, weight: .semibold, design: .rounded))
                    Text(family.label).font(.system(size: (l.cellW * 0.22).clipped(10, 14), weight: .medium))
                }
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(width: l.cellW, height: l.cellH)
                .background(c.opacity(selected ? 0.26 : 0.045), in: RoundedRectangle(cornerRadius: l.cellW * 0.17))
                .overlay(
                    RoundedRectangle(cornerRadius: l.cellW * 0.17).strokeBorder(
                        c.opacity(0.45), style: StrokeStyle(lineWidth: 0.75, dash: [3, 2])))
            }.buttonStyle(SoftPress()).foregroundStyle(c)
                .familyPreview(id, session: session)
                .place(l.rect(3, index + 6))
            Button {
                session.chooseFamily(id)
            } label: {
                HStack(spacing: 6) {
                    Text(family.nameZh).font(.system(size: labelSize, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.83)
                    Capsule().fill(
                        LinearGradient(colors: [c.opacity(0), c], startPoint: .leading, endPoint: .trailing)
                    )
                    .frame(width: l.cellW * 0.57, height: 1)
                    .overlay(alignment: .trailing) { Circle().fill(c).frame(width: 5, height: 5) }
                }
                .foregroundStyle(selected ? c : p.secondary)
                .frame(width: l.x(4) - 10, height: l.cellH, alignment: .trailing)
            }.buttonStyle(SoftPress()).familyPreview(id, session: session)
                .position(x: l.x(4) * 0.5 - 5, y: l.rect(4, 9 + index).midY)
        }
    }

    var body: some View {
        let chosen = session.gridFocus
        ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle()).onTapGesture { if session.pinned { session.flipPin() } }
            ForEach(1...18, id: \.self) { i in
                let row = (i == 1 || i == 18) ? 1 : (i <= 2 || i >= 13) ? 2 : 4
                axis(i, active: chosen?.group == i)
                    .position(x: l.rect(i, row).midX, y: l.y(row) - l.cap * 0.51)
            }
            ForEach(1...7, id: \.self) { i in
                axis(i, active: chosen?.period == i).position(x: l.axis * 0.31, y: l.rect(1, i).midY)
            }
            series(0)
            series(1)
            Hero(session: session, p: p, size: l.hero.size).place(l.hero)
            TileGrid(session: session, l: l, p: p).equatable()
        }.frame(width: l.board, height: l.matrix)
            .modifier(Reflections(session: session, kind: .grid(l)))
            .onHover { if !$0 { session.movePointer(to: nil) } }
            .onDisappear { session.movePointer(to: nil) }
    }
}

private struct TileGrid: View, Equatable {
    let session: Session
    let l: Layout
    let p: Palette

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.session === rhs.session && lhs.l == rhs.l && lhs.p == rhs.p
    }
    var body: some View {
        let chosen = session.pinnedElement
        let mode = session.mode
        let pulse = session.pulse
        ZStack(alignment: .topLeading) {
            ForEach(session.data.elements) { e in
                let relative =
                    chosen.map { $0.group == nil ? $0.category == e.category : $0.group == e.group } ?? false
                Cell(
                    session: session, mark: session.marks[e.number - 1], item: e,
                    size: CGSize(width: l.cellW, height: l.cellH), p: p,
                    mode: mode, pinned: chosen == e,
                    pulse: relative ? pulse : 0
                )
                .equatable().place(l.rect(e.col, e.row))
            }
        }
        .frame(width: l.board, height: l.matrix)
    }
}

private struct Cell: View, Equatable {
    let session: Session
    let mark: TileState
    let item: Element
    let size: CGSize
    let p: Palette
    let mode: MapMode
    let pinned: Bool
    let pulse: Int
    @Environment(\.accessibilityReduceMotion) var reduce
    @Environment(\.colorSchemeContrast) var contrast
    @ViewState private var flash = false

    static func == (a: Self, b: Self) -> Bool {
        a.item == b.item && a.size == b.size && a.p == b.p && a.mode == b.mode
            && a.pinned == b.pinned && a.mark === b.mark
            && a.pulse == b.pulse
    }
    var body: some View {
        let w = size.width
        let h = size.height
        let phase = mark.phase
        let dim = mark.dim
        let tint = p.paint(item, mode: mode, phase: phase)
        let selected = pinned
        let hovered = mark.visible && !pinned && !dim
        let foreground = selected ? (p.dark ? Color(hex: 0x041627) : Color.white) : tint
        let muted = selected ? foreground.opacity(0.84) : p.muted
        let shape = RoundedRectangle(cornerRadius: (w * 0.216).clipped(6, 15), style: .continuous)
        let value = mode == .mass || mode == .charge
        let a =
            selected
            ? tint.mix(with: p.dark ? .white : .black, by: p.dark ? 0.46 : 0.04)
            : (p.dark
                ? tint.mix(with: .white, by: 0.13).opacity(hovered ? 0.35 : 0.141)
                : Color.white.opacity(hovered ? 0.99 : 0.81))
        let b =
            selected
            ? tint.mix(with: p.dark ? Color(hex: 0x006ecf) : .black, by: p.dark ? 0.20 : 0.16)
            : (p.dark
                ? tint.opacity(hovered ? 0.20 : 0.069)
                : tint.mix(with: .white, by: hovered ? 0.75 : 0.87).opacity(hovered ? 0.89 : 0.57))
        let line =
            selected
            ? Color.white.opacity(p.dark ? 0.74 : 0.31)
            : hovered
                ? tint.mix(with: p.ink, by: p.dark ? 0.41 : 0.14)
                : tint.opacity(contrast == .increased ? 0.90 : p.dark ? 0.095 : 0.15)
        return Button {
            session.dismissSearch()
            session.click(item)
        } label: {
            ZStack {
                shape.fill(LinearGradient(colors: [a, b], startPoint: .topLeading, endPoint: .bottomTrailing))
                shape.fill(tint.opacity(flash ? 0.34 : 0))
                shape.strokeBorder(line, lineWidth: hovered ? 1.75 : selected ? 1 : 0.6)
                if pinned {
                    shape.inset(by: -1.6).stroke(p.ink.opacity(0.95), lineWidth: 1.25)
                }
                VStack(spacing: 0) {
                    HStack(spacing: 1) {
                        Text(String(item.number)).lineLimit(1).minimumScaleFactor(0.80)
                        Spacer(minLength: 0)
                        if phase != .solid || mode == .phase || selected {
                            PhaseDot(
                                value: phase,
                                color: selected ? foreground : p.phase(phase).opacity(phase == .solid ? 0.6 : 1),
                                size: (w * 0.097).clipped(3.4, 6))
                        }
                    }
                    .padding(.horizontal, w * 0.105).font(
                        .system(size: min(w * 0.217, h * 0.18).clipped(9, 15), weight: .medium)
                    )
                    .foregroundStyle(muted).frame(height: h * 0.25)
                    Text(item.symbol).font(
                        .system(
                            size: min(w * 0.456, h * 0.365).clipped(14, 34), weight: selected ? .semibold : .medium)
                    )
                    .tracking(-0.45).foregroundStyle(foreground).frame(height: h * 0.40)
                    Text(item.caption(mode))
                        .font(
                            .system(
                                size: value
                                    ? min(w * 0.205, h * 0.215).clipped(8.7, 15)
                                    : min(w * 0.263, h * 0.215).clipped(10, 18), weight: selected ? .medium : .regular
                            )
                        )
                        .monospacedDigit().foregroundStyle(selected ? foreground : p.secondary)
                        .frame(height: h * 0.29)
                }.padding(.horizontal, 1.4)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .transaction { $0.animation = nil }
            }
            .frame(width: w, height: h)
            .shadow(
                color: selected ? tint.opacity(p.dark ? 0.27 : 0.20) : .clear, radius: selected ? w * 0.17 : 0, y: 2)
        }
        .buttonStyle(SoftPress()).focusable(false)
        .opacity(dim ? (pinned || hovered ? 0.72 : 0.19) : 1)
        .animation(reduce ? nil : .easeOut(duration: 0.14), value: dim)
        .accessibilityIdentifier("element-\(item.number)")
        .accessibilityLabel(
            "\(item.number) 号，\(item.nameZh) \(item.symbol)，\(item.nameEn)，\(phase.label)，相对原子质量 \(item.mass)"
        )
        .accessibilityValue(pinned ? "已固定" : hovered ? "悬停预览" : "")
        .accessibilityAddTraits(pinned ? .isSelected : [])
        .onChange(of: pulse) { _, next in
            if next > 0 && !pinned { sparkle() }
        }
        .onChange(of: phase) { _, _ in sparkle() }
    }
    func sparkle() {
        guard !reduce else { return }
        flash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
            withAnimation(.easeOut(duration: 0.39)) { flash = false }
        }
    }
}

private struct Hero: View {
    let session: Session
    let p: Palette
    let size: CGSize
    @Environment(\.accessibilityReduceMotion) var reduce
    var body: some View {
        let e = session.element
        let w = size.width
        let h = size.height
        let tight = w < 465 || h < 159
        let hue = p.family(e.category)
        let phase = session.currentPhase
        let titleSize = min(h * 0.45, w * 0.159).clipped(41, 111)
        let small = (w * 0.024).clipped(10.5, 17)
        HStack(spacing: w * 0.021) {
            ZStack(alignment: .bottomLeading) {
                AtomScene(session: session, p: p)
                GlassEffectContainer(spacing: 3) {
                    HStack(spacing: 5) {
                        PlayControl(session: session, p: p, small: tight)
                        LensButton(icon: "arrow.up.left.and.arrow.down.right", label: "放大观察原子", p: p, small: tight) {
                            session.toggleFocus()
                        }.accessibilityIdentifier("expand")
                            .onHover { session.hint = $0 ? "放大观察原子" : "" }
                    }
                }
            }.frame(width: w * 0.485, height: h)
            VStack(alignment: .leading, spacing: (h * 0.056).clipped(6, 17)) {
                HStack(spacing: tight ? 9 : 15) {
                    Text(e.symbol)
                        .font(.system(size: titleSize, weight: .medium))
                        .tracking(-titleSize * 0.046)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [hue.mix(with: p.ink, by: 0.74), hue], startPoint: .topLeading,
                                endPoint: .bottom)
                        )
                        .fixedSize()
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .lastTextBaseline, spacing: tight ? 4 : 7) {
                            Text(e.nameZh).font(.system(size: (w * 0.057).clipped(19, 38), weight: .semibold))
                            Text(e.pinyin).font(.system(size: small * 1.17)).foregroundStyle(p.muted)
                        }
                        Text(e.nameEn).font(.system(size: small * 1.20, weight: .regular)).foregroundStyle(
                            p.secondary)
                    }
                }
                HStack(spacing: tight ? 6 : 10) {
                    Circle().fill(hue).frame(width: small * 0.64, height: small * 0.64)
                    Text(session.data.category(e.category).nameZh).foregroundStyle(hue)
                    Rectangle().fill(p.line).frame(width: 1, height: small)
                    HStack(spacing: 5) {
                        PhaseDot(value: phase, color: p.phase(phase))
                        Text(phase.label).foregroundStyle(p.secondary)
                    }
                }.font(.system(size: small * 1.02, weight: .medium))
                HStack(spacing: tight ? 12 : 18) {
                    stat("原子序数", String(e.number), tight, small)
                    stat("相对原子质量", e.mass, tight, small)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.72).foregroundStyle(p.ink)
            .frame(width: w * 0.48, alignment: .leading)
        }.frame(width: w, height: h)

    }
    private func stat(_ label: String, _ value: String, _ vertical: Bool, _ font: CGFloat) -> some View {
        let layout =
            vertical
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 5))
        return layout {
            Text(label).font(.system(size: font * 0.92)).foregroundStyle(p.muted)
            Text(value).font(.system(size: font * 1.12, weight: .semibold, design: .rounded)).monospacedDigit()
        }
    }
}
