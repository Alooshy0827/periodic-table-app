import AppKit
import Observation

enum AppearanceMode: String, CaseIterable {
    case system, light, dark

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }
    var override: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

// Per-cell observation keeps a pointer crossing from invalidating every button.
@MainActor @Observable final class TileState {
    var visible = false
    var phase = Phase.unknown
    var dim = false
}

@MainActor @Observable final class Session {
    let data: Catalog
    private let index: ElementIndex
    private let prefs: UserDefaults
    // The reader keeps its last page when the mouse leaves the table.
    // Only a pin is a selection. A preview never fills a cell permanently.
    private(set) var element: Element
    private(set) var pinnedElement: Element?
    private(set) var preview: Element? {
        didSet {
            if let oldValue { marks[oldValue.number - 1].visible = false }
            if let preview { marks[preview.number - 1].visible = true }
        }
    }
    let marks: [TileState]
    var pinned: Bool { pinnedElement != nil }
    var gridFocus: Element? { pinnedElement ?? preview }
    private(set) var page = Page.overview
    var mode = MapMode.category { didSet { if oldValue != mode { previewFamily(nil) } } }
    var appearanceMode: AppearanceMode {
        didSet {
            guard appearanceMode != oldValue else { return }
            prefs.set(appearanceMode.rawValue, forKey: "pt-appearance-mode")
            window?.appearance = appearanceMode.override
        }
    }

    func toggleAppearance() {
        let current = window?.effectiveAppearance ?? NSApp.effectiveAppearance
        appearanceMode = current.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .light : .dark
    }
    var paused: Bool {
        didSet { prefs.set(paused, forKey: "pt-atom-paused") }
    }
    var zoom: CGFloat = 1
    private(set) var expanded = false
    private var oldPage = Page.overview
    let orbit = OrbitMotion()
    let light: PointerLight
    var reflections: Bool {
        didSet {
            prefs.set(!reflections, forKey: "pt-no-light")
            if !reflections { light.move(nil) }
        }
    }
    var camera = 0
    var allowMotion = false
    var focusRequest = 0
    var scrubbing = false
    @ObservationIgnored private var underPointer: Element?
    @ObservationIgnored var receivedMovement = false
    var searchFocused = false
    var query = "" { didSet { if oldValue != query { filter(preferFirst: !query.isEmpty) } } }
    private let thresholds: [Int]
    @ObservationIgnored private var stableRange = 0..<0
    var temperature = 298 {
        didSet {
            guard oldValue != temperature, !stableRange.contains(temperature) else { return }
            updatePhases()
        }
    }
    private(set) var counts: [Phase: Int] = [:]
    private(set) var category: String?
    private(set) var phase: Phase?
    private(set) var hoveringFamily: String?
    private(set) var previewCategory: String?
    private(set) var results: [Element]
    private(set) var highlighted: Set<Int> {
        didSet {
            for n in oldValue.symmetricDifference(highlighted) {
                marks[n - 1].dim = !highlighted.contains(n)
            }
        }
    }
    private(set) var pulse = 0
    var lockedShell: Int?
    var hotShell: Int?
    var hint = ""
    var copied = false
    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored private var pendingFamily: Task<Void, Never>?
    @ObservationIgnored private var copyTask: Task<Void, Never>?

    init(_ catalog: Catalog, prefs: UserDefaults = .standard) {
        data = catalog
        // Integer temperatures change phase at ceil(K). Room temperature uses
        // the recorded state, so both edges of its one-degree interval matter.
        let transitions = catalog.elements.flatMap { [$0.meltK, $0.boilK] }.compactMap { $0 }
        thresholds = Set(transitions.map { Int(ceil($0)) } + [298, 299]).sorted()
        marks = catalog.elements.map { _ in TileState() }
        light = PointerLight(catalog.elements)
        reflections = !prefs.bool(forKey: "pt-no-light")
        index = ElementIndex(catalog)
        self.prefs = prefs
        element = catalog[26]
        results = catalog.elements
        highlighted = Set(catalog.elements.map(\.number))
        // Older two-state preferences could never express the system default.
        appearanceMode = AppearanceMode(rawValue: prefs.string(forKey: "pt-appearance-mode") ?? "") ?? .system
        paused = prefs.bool(forKey: "pt-atom-paused")
        updatePhases()
    }

    var currentPhase: Phase { marks[element.number - 1].phase }
    var currentGroup: String { element.group.map { "第 \($0) 族" } ?? data.category(element.category).nameZh }
    var activeShell: Int? { hotShell ?? lockedShell }
    var hasFilter: Bool { !query.isEmpty || category != nil || phase != nil }
    var positionText: String {
        if results.isEmpty { return "无匹配" }
        if results.count > 1, let i = results.firstIndex(of: element) { return "\(i+1)/\(results.count)" }
        return "\(results.count) 项"
    }
    var filterLabel: String {
        var labels: [String] = []
        if let id = previewCategory ?? category { labels.append(data.category(id).nameZh) }
        if let phase { labels.append(phase.label) }
        labels.append(highlighted.isEmpty ? "没有匹配的元素" : "\(highlighted.count) 种元素")
        if let previewCategory { labels.append(data.category(previewCategory).desc) }
        return labels.joined(separator: "   ·   ")
    }
    private func updatePhases() {
        let k = temperature
        let i = thresholds.firstIndex { $0 > k } ?? thresholds.count
        let low = i == 0 ? Int.min : thresholds[i - 1]
        let high = i == thresholds.count ? Int.max : thresholds[i]
        stableRange = low..<high
        var values = [Phase: Int]()
        var changed = false
        for item in data.elements {
            let next = item.phase(at: k)
            values[next, default: 0] += 1
            let tile = marks[item.number - 1]
            if tile.phase != next {
                tile.phase = next
                changed = true
            }
        }
        if counts != values { counts = values }
        if changed && phase != nil { filter() }
    }

    func movePointer(to item: Element?) {
        if item != nil && hoveringFamily != nil { previewFamily(nil) }
        let hit = item.flatMap { !expanded && highlighted.contains($0.number) ? $0 : nil }
        underPointer = hit
        let next = hit == pinnedElement ? nil : hit
        guard next != preview else { return }
        preview = next
        if let next, !pinned { display(next) }
    }

    private func display(_ item: Element) {
        guard item != element else { return }
        element = item
        lockedShell = nil
        hotShell = nil
        copied = false
        hint = ""
    }

    func select(_ item: Element, pinned: Bool, animate: Bool = false) {
        display(item)
        pinnedElement = pinned ? item : nil
        if preview != nil { preview = nil }
        if animate && pinned { pulse += 1 }
    }

    private func previewFromKeyboard(_ item: Element) {
        underPointer = nil
        select(item, pinned: false)
        if !expanded { preview = item }
    }

    func click(_ item: Element) {
        previewFamily(nil)
        let fix = pinnedElement != item
        if !results.contains(item) { clearFilters() }
        select(item, pinned: fix, animate: true)
        if !fix && underPointer == item { movePointer(to: item) }
    }

    func jump(_ item: Element) {
        if !results.contains(item) { clearFilters() }
        select(item, pinned: true, animate: true)
    }

    func flipPin() {
        let wasPinned = pinned
        select(element, pinned: !wasPinned, animate: true)
        if wasPinned { movePointer(to: underPointer) }
    }
    func show(_ target: Page) {
        guard page != target else { return }
        lockedShell = nil
        hotShell = nil
        page = target
    }
    func previewFamily(_ id: String?) {
        if let id, !receivedMovement || hoveringFamily == id { return }
        if id == nil && hoveringFamily == nil { return }
        hoveringFamily = id
        pendingFamily?.cancel()
        if previewCategory != nil {
            previewCategory = nil
            highlighted = Set(results.map(\.number))
        }
        guard let id, id != category else { return }
        pendingFamily = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(95)) } catch { return }
            guard let self, self.receivedMovement, self.hoveringFamily == id else { return }
            self.previewCategory = id
            self.highlighted = Set(self.matches(category: id).map(\.number))
        }
    }
    func chooseFamily(_ id: String) {
        previewFamily(nil)
        category = category == id ? nil : id
        filter()
    }
    func choosePhase(_ chosen: Phase) {
        phase = phase == chosen ? nil : chosen
        filter()
    }
    private func matches(category id: String?) -> [Element] {
        index.search(query).filter { el in
            (id == nil || el.category == id) && (phase == nil || marks[el.number - 1].phase == phase)
        }
    }
    private func filter(preferFirst: Bool = false) {
        movePointer(to: nil)
        results = matches(category: category)
        highlighted = Set(results.map(\.number))
        if !pinned, let first = results.first, preferFirst || !results.contains(element) {
            if preferFirst { previewFromKeyboard(first) } else { select(first, pinned: false) }
        }
    }
    func clearFilters() {
        previewFamily(nil)
        phase = nil
        category = nil
        if query.isEmpty { filter() } else { query = "" }
    }
    func toggleFocus() {
        movePointer(to: nil)
        previewFamily(nil)
        dismissSearch()
        hint = ""
        if expanded {
            expanded = false
            show(oldPage)
        } else {
            oldPage = page
            expanded = true
            show(.shells)
        }
    }
    func neighbor(_ step: Int) -> Element? {
        let pool = results.filter { step * ($0.number - element.number) > 0 }
        return pool.min { $0.number * step < $1.number * step }
    }
    func reset() {
        if expanded { toggleFocus() }
        clearFilters()
        temperature = 298
        mode = .category
        show(.overview)
        select(element, pinned: false)
    }
    func focusSearch() {
        movePointer(to: nil)
        focusRequest += 1
    }
    func dismissSearch() {
        window?.makeFirstResponder(nil)
        searchFocused = false
    }
    func submitSearch() {
        guard let first = results.first, !query.isEmpty else { return }
        jump(results.contains(element) ? element : first)
        dismissSearch()
    }
    func cycleSearch(_ direction: Int) {
        guard !results.isEmpty else { return }
        let current = results.firstIndex(of: element) ?? (direction == 1 ? -1 : 0)
        let next = (current + results.count + direction) % results.count
        previewFromKeyboard(results[next])
    }
    func escape() {
        if searchFocused {
            query = ""
            dismissSearch()
        } else if expanded {
            toggleFocus()
        } else if pinned {
            flipPin()
        } else if hasFilter {
            clearFilters()
        } else {
            show(.overview)
        }
    }

    enum Step { case left, right, up, down, start, end }
    func navigate(_ step: Step) {
        let target: Element?
        switch step {
        case .start: target = results.first
        case .end: target = results.last
        case .right, .left:
            target = neighbor(step == .right ? 1 : -1)
        case .down, .up:
            let dir = step == .down ? 1 : -1
            target = results.filter { $0.col == element.col && dir * ($0.row - element.row) > 0 }
                .min { $0.row * dir < $1.row * dir }
        }
        if let target {
            if pinned { select(target, pinned: true) } else { previewFromKeyboard(target) }
        }
    }
    var summaryText: String {
        let e = element
        return """
            \(e.number). \(e.nameZh)（\(e.pinyin)）\(e.nameEn) [\(e.symbol)]
            \(data.category(e.category).nameZh) · 第 \(e.period) 周期 · \(currentGroup) · \(temperature) K \(currentPhase.label)
            相对原子质量 \(e.mass) · 电子排布 \(e.config)
            \(e.summary)
            """
    }
    func copy() {
        let board = NSPasteboard.general
        board.clearContents()
        copied = board.setString(summaryText, forType: .string)
        copyTask?.cancel()
        copyTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1.7)) } catch { return }
            self?.copied = false
        }
    }
}
