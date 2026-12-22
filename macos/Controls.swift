import AppKit
import SwiftUI

struct TopBar: View {
    let session: Session
    let p: Palette
    let l: Layout
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) var reduce
    @Namespace private var segments
    @FocusState private var editing: Bool

    private var modeWidth: CGFloat { (l.w * 0.252).clipped(304, 392) }
    private var searchWidth: CGFloat {
        let maximum = min(l.w - l.edge - 250 - modeWidth - 56, l.rail - (l.compact ? 47 : 52))
        return editing || !session.query.isEmpty ? maximum : min(maximum, (l.w * 0.152).clipped(178, 252))
    }

    private var modes: some View {
        HStack(spacing: 1) {
            ForEach(MapMode.allCases, id: \.self) { mode in
                let active = mode == session.mode
                Button {
                    session.mode = mode
                } label: {
                    Text(mode.rawValue)
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .font(.system(size: l.compact ? 12.5 : 14, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? p.ink : p.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if active {
                                Capsule().fill(p.dark ? Color.white.opacity(0.23) : Color.white.opacity(0.80))
                                    .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.7))
                                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                                    .matchedGeometryEffect(id: "map", in: segments)
                            }
                        }
                }
                .buttonStyle(SoftPress()).accessibilityLabel(mode.rawValue)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier("view-" + mode.rawValue)
            }
        }
        .animation(reduce ? nil : .spring(response: 0.32, dampingFraction: 0.83), value: session.mode)
        .padding(4).frame(width: modeWidth, height: l.compact ? 37 : 42)
        .clearGlass(session)
    }
    private var search: some View {
        HStack(spacing: l.compact ? 5 : 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium))
                .foregroundStyle(editing || p.dark ? p.ink : p.secondary)
            ZStack(alignment: .leading) {
                if session.query.isEmpty && !editing {
                    Text("搜索元素")
                        .lineLimit(1).font(.system(size: 13)).foregroundStyle(
                            p.dark ? p.ink.opacity(0.96) : p.secondary
                        )
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                TextField("", text: Binding(get: { session.query }, set: { session.query = $0 }))
                    .font(.system(size: 13)).foregroundStyle(p.ink)
                    .textFieldStyle(.plain).focused($editing).onSubmit { session.submitSearch() }
                    .disableAutocorrection(true).accessibilityIdentifier("search")
                    .accessibilityLabel("搜索元素，支持名称、符号、拼音或序数")
            }
            if !session.query.isEmpty {
                Text(session.positionText)
                    .monospacedDigit().font(.system(size: 11, weight: .medium))
                    .foregroundStyle(session.results.isEmpty ? Color.red : p.secondary)
                    .fixedSize()
                Button {
                    session.query = ""
                    editing = true
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(p.secondary)
                }.buttonStyle(.plain).accessibilityLabel("清空搜索")
            } else if !editing {
                Text("⌘F").font(.system(size: 11, weight: .medium)).foregroundStyle(p.secondary.opacity(0.9))
            }
        }
        .padding(.horizontal, 14)
        .frame(width: searchWidth, height: l.compact ? 37 : 42)
        .background(p.base.opacity(p.dark ? 0.16 : 0.08), in: .capsule)
        .clearGlass(session)
        .overlay(
            Capsule().strokeBorder(editing ? p.accent.opacity(0.85) : .clear, lineWidth: 1.5).allowsHitTesting(false)
        )
        .animation(reduce ? nil : .spring(response: 0.31, dampingFraction: 0.9), value: editing)
        .contentShape(Capsule()).onTapGesture { editing = true }
        .onChange(of: editing) { _, focused in session.searchFocused = focused }
        .onChange(of: session.searchFocused) { _, focused in if !focused { editing = false } }
        .onChange(of: session.focusRequest) { _, _ in
            editing = true
            DispatchQueue.main.async {
                (session.window?.firstResponder as? NSTextView)?.selectAll(nil)
            }
        }
    }

    var body: some View {
        let buttonSize: CGFloat = l.compact ? 37 : 42
        let center = l.w * 0.5
        ZStack {
            Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture())
            Text("元素周期表")
                .font(.system(size: l.compact ? 15 : 17, weight: .semibold))
                .foregroundStyle(p.ink)
                .fixedSize().frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 95 / min(1, scale)).allowsHitTesting(false)
            GlassEffectContainer(spacing: 6) {
                ZStack {
                    modes.position(x: center, y: l.bar / 2)
                    HStack(spacing: 10) {
                        search
                        Button {
                            session.toggleAppearance()
                        } label: {
                            Image(systemName: p.dark ? "sun.max" : "moon.stars")
                                .font(.system(size: 17, weight: .medium))
                                .contentTransition(.symbolEffect(.replace))
                                .foregroundStyle(p.ink)
                                .frame(width: buttonSize, height: buttonSize)
                                .clearGlass(session, interactive: true)
                        }.buttonStyle(.plain)
                            .accessibilityLabel(p.dark ? "切换浅色模式" : "切换深色模式")
                            .accessibilityIdentifier("theme")
                            .accessibilityValue(session.appearanceMode.title)
                            .contextMenu {
                                Picker("外观", selection: Bindable(session).appearanceMode) {
                                    ForEach(AppearanceMode.allCases, id: \.self) { mode in
                                        Text(mode.title).tag(mode)
                                    }
                                }.pickerStyle(.inline)
                            }
                    }.padding(.trailing, l.edge)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }.frame(width: l.w, height: l.bar)
            .offset(y: min(0, 31.5 - l.bar / 2))
    }
}

extension View {
    @MainActor func familyPreview(_ id: String, session: Session) -> some View {
        onContinuousHover { state in
            switch state {
            case .active: session.previewFamily(id)
            case .ended: if session.hoveringFamily == id { session.previewFamily(nil) }
            }
        }
    }
}

struct Legend: View {
    let session: Session
    let p: Palette
    let l: Layout
    @Environment(\.accessibilityReduceMotion) var reduce
    private var textSize: CGFloat { (l.board * 0.0126).clipped(10.5, 15) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if session.hasFilter || session.previewCategory != nil {
                    Text(session.filterLabel).foregroundStyle(p.secondary).lineLimit(1)
                    if session.hasFilter {
                        Button {
                            session.clearFilters()
                        } label: {
                            Label("清除筛选", systemImage: "xmark.circle.fill").foregroundStyle(p.accent)
                        }.buttonStyle(SoftPress()).fixedSize().accessibilityIdentifier("clear-filters")
                    }
                }
            }.font(.system(size: textSize - 0.4)).frame(height: l.legend * 0.33)
            Group {
                switch session.mode {
                case .category: families
                case .phase: melting
                case .mass, .charge: ramp
                }
            }.frame(height: l.legend * 0.51)
            Spacer(minLength: 0)
        }
        .padding(.leading, l.axis * 0.6)
        .frame(width: l.board, height: l.legend)
    }

    private var families: some View {
        HStack(spacing: 0) {
            ForEach(session.data.categories) { c in
                let active = session.category == c.id
                let tint = p.family(c.id)
                let lit = active || session.hoveringFamily == c.id
                Button {
                    session.chooseFamily(c.id)
                } label: {
                    HStack(spacing: l.compact ? 3 : 6) {
                        Circle().fill(tint)
                            .frame(width: textSize * 0.72, height: textSize * 0.72)
                        Text(c.label).font(.system(size: textSize, weight: lit ? .semibold : .regular))
                            .foregroundStyle(lit ? tint : p.secondary)
                            .lineLimit(1).minimumScaleFactor(0.86)
                    }.padding(.horizontal, l.compact ? 2 : 6)
                        .frame(height: min(32, l.legend * 0.46))
                        .background(tint.opacity(lit ? 0.13 : 0), in: .capsule)
                        .overlay(Capsule().strokeBorder(tint.opacity(active ? 0.4 : 0), lineWidth: 0.85))
                }
                .buttonStyle(SoftPress()).accessibilityLabel("筛选" + c.nameZh)
                .accessibilityAddTraits(active ? .isSelected : [])
                .familyPreview(c.id, session: session)
                if c.id != session.data.categories.last?.id { Spacer(minLength: 0) }
            }
        }
    }
    private var ramp: some View {
        let mass = session.mode == .mass
        return HStack(spacing: 12) {
            Text(mass ? "相对原子质量" : "电负性 · Pauling").foregroundStyle(p.ink)
            Text(mass ? "1" : "0.7")
            Capsule().fill(
                LinearGradient(
                    colors: [0, 0.5, 1].map { p.ramp(session.mode, $0) }, startPoint: .leading, endPoint: .trailing)
            )
            .frame(width: l.board * 0.44, height: 7)
            Text(mass ? "294" : "3.98")
            if !mass { Text("—  未知").foregroundStyle(p.muted) }
        }.font(.system(size: textSize, weight: .medium)).foregroundStyle(p.secondary)
    }
    private func jump(_ title: String, _ k: Double) -> some View {
        Button {
            session.temperature = Int(k.rounded(.up))
        } label: {
            HStack(spacing: 5) {
                Text(title).foregroundStyle(p.secondary)
                Text("\(k.clean) K").foregroundStyle(p.ink).fontWeight(.semibold)
            }.padding(.vertical, 5).padding(.horizontal, 6)
                .background(p.ink.opacity(0.052), in: .capsule)
        }.disabled(k > 6000).buttonStyle(SoftPress())
    }
    private var melting: some View {
        let e = session.element
        let phase = session.currentPhase
        return HStack(spacing: l.compact ? 7 : 15) {
            PhaseDot(value: phase, color: p.phase(phase))
            Text(e.nameZh + " · " + phase.label).foregroundStyle(p.phase(phase))
            if e.phase != .unknown, let m = e.meltK, let b = e.boilK, b >= m {
                GeometryReader { rect in
                    let width = rect.size.width
                    let a = min(1, m / 6000) * width
                    let c = min(1, b / 6000) * width
                    HStack(spacing: 0) {
                        p.phase(.solid).frame(width: a)
                        p.phase(.liquid).frame(width: c - a)
                        p.phase(.gas).frame(width: width - c)
                    }.frame(height: 6).clipShape(Capsule()).position(x: width / 2, y: 8)
                    Capsule().fill(p.ink).frame(width: 3, height: 14)
                        .overlay(Capsule().stroke(p.base, lineWidth: 1))
                        .position(x: width * CGFloat(session.temperature) / 6000, y: 8)
                }.frame(width: l.board * 0.39, height: 16)
                jump("熔点", m)
                jump("沸点", b)
            } else {
                Text("没有完整的物态区间数据").foregroundStyle(p.muted)
            }
        }.font(.system(size: textSize, weight: .medium))
    }
}

struct Console: View {
    let session: Session
    let p: Palette
    let l: Layout
    @ViewState private var over: Phase?
    @FocusState private var sliderFocused: Bool
    private var font: CGFloat { (l.board * 0.0129).clipped(11, 15) }
    private var phases: some View {
        HStack(spacing: l.compact ? 1 : 4) {
            ForEach(Phase.allCases, id: \.self) { phase in
                let active = session.phase == phase
                let tint = p.phase(phase)
                Button {
                    session.choosePhase(phase)
                } label: {
                    HStack(spacing: 4) {
                        PhaseDot(value: phase, color: tint, size: 7)
                        Text(phase.label).foregroundStyle(active ? tint : p.secondary)
                        Text(String(session.counts[phase, default: 0]))
                            .monospacedDigit().fontWeight(.semibold).foregroundStyle(p.ink)
                            .frame(minWidth: font * 1.37, alignment: .leading)
                    }
                    .font(.system(size: font)).lineLimit(1).minimumScaleFactor(0.90)
                    .padding(.horizontal, l.compact ? 4 : 8).frame(height: 29)
                    .background(tint.opacity(active ? 0.20 : (over == phase ? 0.095 : 0)), in: .capsule)
                    .overlay(Capsule().strokeBorder(tint.opacity(active ? 0.5 : 0), lineWidth: 0.7))
                }.buttonStyle(SoftPress()).accessibilityAddTraits(active ? .isSelected : [])
                    .onHover { over = $0 ? phase : nil }
            }
        }.fixedSize()
    }
    var body: some View {
        let compact = l.compact
        HStack(spacing: compact ? 8 : 14) {
            HStack(spacing: compact ? 6 : 10) {
                Image(systemName: "thermometer.medium").font(.system(size: compact ? 15 : 18, weight: .medium))
                    .foregroundStyle(p.secondary)
                Text(String(session.temperature) + " K").font(
                    .system(size: font + 2, weight: .semibold, design: .rounded))
                Text(String(Int((Double(session.temperature) - 273.15).rounded())) + " °C")
                    .font(.system(size: font - 0.5)).foregroundStyle(p.secondary)
            }.monospacedDigit().fixedSize().frame(width: compact ? 127 : 153, alignment: .leading)
            Slider(
                value: Binding(
                    get: { Double(session.temperature) }, set: { session.temperature = Int($0.rounded()) }),
                in: 0...6000
            ) {
                Text("温度")
            } onEditingChanged: { changing in
                if changing {
                    session.dismissSearch()
                    session.scrubbing = true
                }
            }
            .labelsHidden().controlSize(.large)
            .tint(p.accent.opacity(0.28)).focused($sliderFocused)
            .background {
                Capsule().fill(
                    LinearGradient(
                        colors: [
                            Color(hex: 0x498aff), Color(hex: 0x4addf6), Color(hex: 0xa4eea2),
                            Color(hex: 0xffd570), Color(hex: 0xff715f), Color(hex: 0xff417a),
                        ], startPoint: .leading, endPoint: .trailing)
                )
                .frame(height: 6.0).opacity(p.dark ? 0.92 : 0.88)
                .padding(.horizontal, 2)
            }
            .accessibilityValue("\(session.temperature) 开尔文")
            .accessibilityIdentifier("temperature")
            .onChange(of: sliderFocused) { _, value in session.scrubbing = value }
            Button {
                session.temperature = 298
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.counterclockwise")
                    Text("常温")
                }
                .font(.system(size: font, weight: .medium)).foregroundStyle(p.secondary)
                .padding(.horizontal, compact ? 4 : 8).frame(height: 28)
                .background(p.ink.opacity(0.08), in: .capsule)
            }.fixedSize().buttonStyle(SoftPress()).accessibilityLabel("恢复常温 298 K")
            Rectangle().fill(p.line).frame(width: 1, height: 18)
            phases
        }
        .padding(.horizontal, compact ? 10 : 17)
        .frame(width: l.board, height: l.console)
        .foregroundStyle(p.ink)
        .clearGlass(session)
    }
}
