import Foundation

enum Phase: String, Codable, CaseIterable {
    case solid, liquid, gas, unknown
    var label: String {
        switch self {
        case .solid: "固态"
        case .liquid: "液态"
        case .gas: "气态"
        case .unknown: "未知"
        }
    }
}

enum MapMode: String, CaseIterable {
    case category = "分类"
    case phase = "物态"
    case charge = "电负性"
    case mass = "原子质量"

}

enum Page: String, CaseIterable {
    case overview = "概览"
    case shells = "电子层"
    case family = "相关元素"
}

struct Family: Decodable, Identifiable {
    let id, nameZh, nameEn, desc: String
    var label: String { nameZh.replacingOccurrences(of: "系元素", with: "系") }
}

struct Element: Decodable, Identifiable, Equatable {
    let number: Int
    let symbol, nameZh, pinyin, nameEn, mass, category: String
    let period, row, col: Int
    let group: Int?
    let phase: Phase
    let shells: [Int]
    let config: String
    let electronegativity, meltK, boilK, density: Double?
    let densityUnit, year, summary: String
    var id: Int { number }
    static func == (lhs: Element, rhs: Element) -> Bool { lhs.id == rhs.id }

    func phase(at k: Int) -> Phase {
        if k == 298 || phase == .unknown { return phase }
        if let boilK, Double(k) >= boilK { return .gas }
        guard let meltK else { return .unknown }
        if Double(k) < meltK { return .solid }
        return boilK == nil ? .unknown : .liquid
    }

    var massNumber: Double { Double(mass.trimmingCharacters(in: CharacterSet(charactersIn: "()"))) ?? 0 }
    var en: String { electronegativity.map { String(format: "%.2f", $0) } ?? "—" }
    var densityText: String { density.map { "\($0.clean) \(densityUnit)" } ?? "—" }
    func caption(_ mode: MapMode) -> String {
        switch mode {
        case .mass: mass
        case .charge: en
        default: nameZh
        }
    }
}

extension Double {
    var clean: String { rounded() == self ? String(Int(self)) : String(self) }
    var celsius: String { String(format: self < 100 ? "%.1f" : "%.0f", self - 273.15) }
}

struct Catalog: Decodable {
    let elements: [Element]
    let categories: [Family]
    let groups: [String]

    subscript(_ n: Int) -> Element { elements[n - 1] }
    func category(_ id: String) -> Family { categories.first { $0.id == id }! }
    func relatives(_ el: Element) -> [Element] {
        elements.filter { el.group == nil ? $0.category == el.category : $0.group == el.group }
    }
    static func load(_ url: URL) throws -> Catalog {
        let data = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
        guard data.elements.count == 118, data.groups.count == 18,
            data.elements.enumerated().allSatisfy({ i, el in
                el.number == i + 1 && (1...18).contains(el.col) && (1...10).contains(el.row)
                    && el.shells.count <= 7 && el.shells.reduce(0, +) == el.number
                    && data.categories.contains(where: { $0.id == el.category })
            })
        else { throw CocoaError(.fileReadCorruptFile) }
        return data
    }
}

struct ElementIndex {
    private struct Term {
        let element: Element
        let symbol: String
        let names, category: [String]
    }
    private let terms: [Term]

    static func fold(_ input: String) -> String {
        input.lowercased().decomposedStringWithCanonicalMapping
            .replacingOccurrences(of: "u\u{308}", with: "v", options: .literal)
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
    }

    init(_ data: Catalog) {
        terms = data.elements.map {
            let c = data.category($0.category)
            return Term(
                element: $0, symbol: $0.symbol.lowercased(),
                names: [$0.nameZh, $0.nameEn.lowercased(), Self.fold($0.pinyin)],
                category: [c.nameZh, c.nameEn.lowercased()])
        }
    }

    func search(_ query: String) -> [Element] {
        let raw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let q = Self.fold(raw)
        if q.isEmpty { return terms.map(\.element) }
        if q.allSatisfy(\.isNumber) { return terms.filter { $0.element.number == Int(q) }.map(\.element) }
        if q != raw.lowercased() {
            let spoken = terms.filter { $0.element.pinyin == raw.lowercased() }
            if !spoken.isEmpty { return spoken.map(\.element) }
        }
        let symbol = terms.first { $0.symbol == q }?.element
        if let symbol, raw != raw.lowercased() { return [symbol] }
        var exact = terms.filter { $0.element != symbol && $0.names.contains(q) }.map(\.element)
        if let symbol { exact.insert(symbol, at: 0) }
        if !exact.isEmpty { return exact }
        let family = terms.filter { $0.category.contains(q) }
        if !family.isEmpty { return family.map(\.element) }
        var ranked = [[Element]](repeating: [], count: 3)
        for t in terms {
            if t.symbol.hasPrefix(q) || t.names.contains(where: { $0.hasPrefix(q) }) {
                ranked[0].append(t.element)
            } else if t.names.contains(where: { $0.contains(q) }) {
                ranked[1].append(t.element)
            } else if t.category.contains(where: { $0.contains(q) }) {
                ranked[2].append(t.element)
            }
        }
        return ranked.flatMap { $0 }
    }
}
