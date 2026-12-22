import SwiftUI

struct Inspector: View {
    let session: Session
    let l: Layout
    let p: Palette
    @ViewState private var scrolled = false
    private var e: Element { session.element }
    private var tint: Color { p.family(e.category) }
    private var inset: CGFloat { (l.rail * 0.067).clipped(16, 28) }
    private var gap: CGFloat { (l.content * (l.short ? 0.0215 : 0.0265)).clipped(12, 27) }
    private var bodySize: CGFloat { (l.rail * 0.041).clipped(12.5, 16) }
    private var small: CGFloat { bodySize - 1 }
    private var caption: CGFloat { bodySize - 2 }
    private var line: some View { Rectangle().fill(p.line).frame(height: 0.8) }
    private var header: some View {
        HStack(alignment: .center, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(e.nameZh).font(.system(size: bodySize + (l.short ? 9 : 13), weight: .semibold))
                Text(e.nameEn).font(.system(size: bodySize, weight: .medium))
                    .foregroundStyle(p.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.72)
            Spacer(minLength: 2)
            Button {
                session.copy()
            } label: {
                Image(systemName: session.copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: bodySize + 1, weight: .medium))
                    .foregroundStyle(session.copied ? tint : p.ink)
                    .frame(width: 32, height: 32)
                    .contentTransition(.symbolEffect(.replace))
            }.buttonStyle(.plain)
                .onHover { session.hint = $0 ? "复制元素摘要" : "" }
                .accessibilityLabel("复制元素摘要").accessibilityIdentifier("copy")
            Button {
                session.flipPin()
            } label: {
                Image(systemName: session.pinned ? "pin.fill" : "pin")
                    .font(.system(size: bodySize + 2, weight: .medium))
                    .frame(width: 34, height: 34)
                    .foregroundStyle(session.pinned ? (p.dark ? Color.black : Color.white) : p.ink)
                    .background(session.pinned ? tint : p.ink.opacity(0.105), in: .circle)
                    .contentTransition(.symbolEffect(.replace))
            }.buttonStyle(SoftPress())
                .onHover { session.hint = $0 ? (session.pinned ? "取消固定，恢复预览" : "固定当前元素") : "" }
                .accessibilityIdentifier("pin")
                .accessibilityLabel(session.pinned ? "取消固定，恢复预览" : "固定当前元素")
        }
    }
    private var pages: some View {
        InspectorSections(session: session, page: session.page)
            .frame(height: l.short ? 28 : 32)
            .background(p.base.opacity(0.105), in: .capsule)
            .accessibilityIdentifier("inspector-tabs")
    }
    private var hint: String {
        if session.copied { return "已复制\(e.nameZh)的摘要" }
        if !session.hint.isEmpty { return session.hint }
        if session.expanded { return "拖动旋转   ·   双击复位   ·   Esc 返回" }
        if session.pinned { return "已固定\(e.nameZh)   ·   Esc 取消固定" }
        if session.preview != nil { return "预览中   ·   点击元素固定" }
        if session.page == .shells { return "选择电子层，联动查看立体模型" }
        if session.page == .family { return "点击任意元素跳转并固定" }
        return "未选中   ·   悬停预览   ·   点击固定"
    }
    var body: some View {
        VStack(spacing: 0) {
            header.padding(.top, inset * 0.94)
            pages.padding(.top, gap * 0.82)
            ScrollViewReader { scroll in
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: gap).id("top")
                        switch session.page {
                        case .overview: overview
                        case .shells: shells
                        case .family: family
                        }
                        Color.clear.frame(height: gap * 0.7)
                    }
                    .frame(maxWidth: .infinity)
                }.scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                    .onScrollGeometryChange(for: Bool.self) { metrics in
                        metrics.contentOffset.y + metrics.contentInsets.top > 0.5
                    } action: { _, offset in
                        scrolled = offset
                    }
                    .onChange(of: session.page) { _, _ in if scrolled { scroll.scrollTo("top", anchor: .top) } }
                    .onChange(of: e.number) { old, _ in
                        guard scrolled else { return }
                        let prev = session.data[old]
                        if session.page != .family || prev.category != e.category || prev.group != e.group {
                            scroll.scrollTo("top", anchor: .top)
                        }
                    }
            }
            .padding(.top, 3)
            line
            Text(hint).font(.system(size: caption, weight: .medium))
                .foregroundStyle(session.pinned || session.copied ? tint : p.muted)
                .lineLimit(1).minimumScaleFactor(0.80)
                .frame(height: l.short ? 34 : 42)
        }
        .padding(.horizontal, inset)
        .frame(width: l.rail, height: l.content)
        .foregroundStyle(p.ink)
        .clearGlass(session, radius: l.compact ? 26 : 33)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("inspector")
    }

    private func fact(_ label: String, _ value: String, _ main: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(label).font(.system(size: small, weight: .regular))
                if !main { Text("Pauling").font(.system(size: caption - 1)).foregroundStyle(p.secondary) }
            }.foregroundStyle(p.dark ? p.ink.opacity(0.92) : p.secondary)
            Text(value).font(.system(size: (l.rail * 0.095).clipped(25, 39), weight: .medium))
                .monospacedDigit().tracking(-0.88).foregroundStyle(
                    main ? tint.mix(with: p.ink, by: p.dark ? 0.28 : 0.04) : p.ink
                )
                .contentTransition(.identity)
        }.lineLimit(1).minimumScaleFactor(0.77)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func row(_ icon: String, _ name: String, _ value: String, _ extra: String? = nil) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: small + 0.5, weight: .regular))
                .foregroundStyle(p.secondary).frame(width: 17)
            Text(name).font(.system(size: bodySize)).foregroundStyle(p.secondary)
            Spacer(minLength: 2)
            Text(value).font(.system(size: bodySize, weight: .medium))
            if let extra { Text(extra).font(.system(size: caption)).foregroundStyle(p.secondary) }
        }
        .lineLimit(1).minimumScaleFactor(0.78).monospacedDigit()
        .frame(height: (l.content * 0.047).clipped(28, 43))
        .accessibilityElement(children: .combine)
    }
    private func thermal(_ icon: String, _ name: String, _ k: Double?) -> some View {
        row(icon, name, k.map { "\($0.celsius) °C" } ?? "—", k.map { "\($0.clean) K" })
    }
    private var configuration: some View {
        Text(e.config).font(.system(size: bodySize + 2, weight: .medium, design: .rounded))
            .foregroundStyle(p.secondary).lineLimit(1).minimumScaleFactor(0.65)
    }
    private var overview: some View {
        VStack(alignment: .leading, spacing: gap) {
            HStack(spacing: inset * 0.75) {
                fact("相对原子质量", e.mass, true)
                fact("电负性", e.en, false)
            }.padding(.vertical, l.short ? 0 : 4)
            line
            VStack(spacing: 0) {
                thermal("thermometer.low", "熔点", e.meltK)
                thermal("thermometer.high", "沸点", e.boilK)
                row("cube", "密度", e.densityText)
                row("square.grid.3x3", "周期 / 族", "第 \(e.period) 周期 · \(session.currentGroup)")
                row("calendar", "发现年代", e.year)
            }
            line
            Button {
                session.show(.shells)
            } label: {
                VStack(alignment: .leading, spacing: gap * 0.52) {
                    HStack {
                        Text("电子排布").font(.system(size: bodySize + 1, weight: .semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: caption, weight: .semibold))
                            .foregroundStyle(p.muted)
                    }
                    configuration
                    HStack(spacing: 0) {
                        ForEach(Array(e.shells.enumerated()), id: \.offset) { i, count in
                            if i > 0 {
                                Rectangle().fill(tint.opacity(0.4)).frame(maxWidth: l.rail * 0.065).frame(height: 1)
                            }
                            Text(String(count))
                                .font(.system(size: caption + 0.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(tint).frame(width: bodySize * 2.08, height: bodySize * 2.08)
                                .background(tint.opacity(0.135), in: .circle)

                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }.buttonStyle(SoftPress()).accessibilityLabel("电子排布 \(e.config)，查看电子层")
            line
            VStack(alignment: .leading, spacing: gap * 0.48) {
                Text("特点与应用").font(.system(size: bodySize + 1, weight: .semibold))
                Text(e.summary).font(.system(size: bodySize))
                    .foregroundStyle(p.secondary)
                    .lineSpacing(bodySize * 0.46).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
        }
    }

    private var shells: some View {
        let maxCount = e.shells.max() ?? 1
        return VStack(spacing: gap * 0.7) {
            ShellPlot(item: e, selected: session.activeShell, tint: tint, p: p)
                .frame(width: min(l.content * 0.277, l.rail * 0.67), height: min(l.content * 0.277, l.rail * 0.67))
            configuration
            HStack {
                Text("共 \(e.shells.count) 层")
                Spacer()
                Text("电子总数 \(e.number)")
                Spacer()
                Text("最外层 \(e.shells.last ?? 0)")
            }.font(.system(size: small)).foregroundStyle(p.secondary)
            line
            VStack(spacing: 3) {
                ForEach(Array(e.shells.enumerated()), id: \.offset) { i, count in
                    let name = ["K", "L", "M", "N", "O", "P", "Q"][i]
                    let active = session.activeShell == i
                    Button {
                        session.lockedShell = session.lockedShell == i ? nil : i
                    } label: {
                        HStack(spacing: 10) {
                            Text("\(name) 层").frame(width: 33, alignment: .leading)
                            GeometryReader { g in
                                Capsule().fill(p.line)
                                Capsule().fill(tint.opacity(active ? 1 : 0.65))
                                    .frame(width: g.size.width * CGFloat(count) / CGFloat(maxCount))
                            }.frame(height: 5)
                            Text(String(count)).monospacedDigit().frame(width: 24, alignment: .trailing)
                        }
                        .font(.system(size: bodySize, weight: .medium))
                        .foregroundStyle(active ? tint : p.ink)
                        .padding(.horizontal, 9)
                        .frame(height: (l.content * 0.05).clipped(29, 43))
                        .background(tint.opacity(active ? 0.13 : 0), in: .rect(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10).stroke(
                                session.lockedShell == i ? tint.opacity(0.6) : .clear, lineWidth: 1))
                    }
                    .buttonStyle(SoftPress()).accessibilityLabel("\(name) 层，\(count) 个电子")
                    .accessibilityAddTraits(session.lockedShell == i ? .isSelected : [])
                    .onContinuousHover { state in
                        switch state {
                        case .active:
                            if session.receivedMovement && session.hotShell != i { session.hotShell = i }
                        case .ended:
                            if session.hotShell == i { session.hotShell = nil }
                        }
                    }
                }
            }
        }
    }
    private func familyRow(_ item: Element?) -> some View {
        let here = item != nil && item == session.gridFocus
        return HStack(spacing: 2) {
            Text(item.map { String($0.number) } ?? "序数").frame(width: l.rail * 0.13)
            Text(item?.symbol ?? "符号").fontWeight(item == nil ? .regular : .semibold)
                .foregroundStyle(item.map { p.family($0.category) } ?? p.muted)
                .frame(width: l.rail * 0.14)
            Text(item?.nameZh ?? "名称").frame(width: l.rail * 0.15)
            Spacer()
            Text(item?.mass ?? "相对质量").monospacedDigit().lineLimit(1)
        }
        .font(.system(size: item == nil ? caption : bodySize))
        .foregroundStyle(item == nil ? p.muted : p.ink)
        .padding(.horizontal, 9)
        .frame(height: item == nil ? 26 : (l.content * 0.057).clipped(35, 50))
        .background(tint.opacity(here ? 0.17 : 0), in: .rect(cornerRadius: 10))
        .contentShape(Rectangle())
    }

    private var family: some View {
        let neighbors = session.data.elements.filter { abs($0.number - e.number) <= 1 }
        let familyName = session.currentGroup + (e.group.map { "   ·   " + session.data.groups[$0 - 1] } ?? "")
        return VStack(alignment: .leading, spacing: gap * 0.72) {
            Text("相邻原子序数").font(.system(size: bodySize + 1, weight: .semibold))
            HStack(spacing: 8) {
                ForEach(neighbors) { item in
                    let hue = p.family(item.category)
                    Button {
                        session.jump(item)
                    } label: {
                        VStack(spacing: 3) {
                            Text(item.symbol).font(.system(size: bodySize * 1.5, weight: .semibold)).foregroundStyle(
                                hue)
                            Text("\(item.number) · \(item.nameZh)").font(.system(size: caption)).foregroundStyle(
                                p.secondary)
                        }.frame(maxWidth: .infinity).frame(height: bodySize * 4.6)
                            .background(hue.opacity(0.09), in: .rect(cornerRadius: 14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14).strokeBorder(
                                    hue.opacity(item == session.gridFocus ? 0.8 : 0.17), lineWidth: 1))
                    }.buttonStyle(SoftPress())
                }
            }
            line
            Text(familyName).font(.system(size: bodySize + 1, weight: .semibold))
            VStack(spacing: 2) {
                familyRow(nil)
                ForEach(session.data.relatives(e)) { item in
                    Button {
                        session.jump(item)
                    } label: {
                        familyRow(item)
                    }
                    .buttonStyle(SoftPress())
                    .accessibilityLabel("跳到\(item.nameZh)，\(item.symbol)")
                    .accessibilityAddTraits(item == session.pinnedElement ? .isSelected : [])
                }
            }
        }
    }
}

struct ShellPlot: View {
    let item: Element
    let selected: Int?
    let tint: Color
    let p: Palette
    var body: some View {
        ZStack {
            Canvas { context, size in
                let r = size.width / 2
                func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
                    Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                }
                for (i, count) in item.shells.enumerated() {
                    let radius = r * (0.21 + 0.74 * CGFloat(i + 1) / CGFloat(item.shells.count))
                    context.opacity = selected == nil || selected == i ? 1 : 0.15
                    context.stroke(
                        disc(r, r, radius), with: .color(tint.opacity(selected == i ? 1 : 0.42)),
                        lineWidth: selected == i ? 1.5 : 0.75)
                    for j in 0..<count {
                        let angle = Double(j) * 2 * Double.pi / Double(count) - Double.pi / 2 + Double(i) * 0.14
                        context.fill(
                            disc(r + radius * cos(angle), r + radius * sin(angle), r * 0.029),
                            with: .color(tint.mix(with: p.ink, by: 0.24)))
                    }
                }
            }
            Text(item.symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
                .frame(width: 34, height: 34).background(tint.opacity(0.15), in: .circle)
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel("电子层分布，" + item.shells.map(String.init).joined(separator: "、"))
    }
}

private struct InspectorSections: NSViewRepresentable {
    let session: Session
    let page: Page
    @MainActor final class Coordinator: NSObject {
        let session: Session
        init(_ session: Session) { self.session = session }
        @objc func change(_ sender: NSSegmentedControl) {
            let i = sender.selectedSegment
            if Page.allCases.indices.contains(i) { session.show(Page.allCases[i]) }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(session) }
    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: Page.allCases.map(\.rawValue), trackingMode: .selectOne,
            target: context.coordinator, action: #selector(Coordinator.change(_:)))
        control.controlSize = .large
        control.borderShape = .capsule
        control.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        control.segmentDistribution = .fillEqually
        control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        control.setAccessibilityLabel("元素资料")
        return control
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSegmentedControl, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? nsView.intrinsicContentSize.width, height: nsView.intrinsicContentSize.height)
    }
    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        let index = Page.allCases.firstIndex(of: page)!
        if control.selectedSegment != index { control.selectedSegment = index }
    }
}
