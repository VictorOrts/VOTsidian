import SwiftUI

/// El índice de una nota: sus títulos, en el mismo orden y con las mismas reglas que los pinta `MDParser.blocks`.
enum NoteOutline {
    struct Item: Equatable { var level: Int; var title: String; var line: Int }

    static func anchor(_ index: Int) -> String { "titulo-\(index)" }

    static func items(_ text: String) -> [Item] {
        guard text.utf8.contains(UInt8(ascii: "#")) else { return [] }
        let lines = MD.lines(text)
        var out: [Item] = []
        var inside = false
        var first = 0
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") { first = end + 1 }
        for i in first..<max(lines.count, first) where lines[i].utf8.contains(where: { $0 == UInt8(ascii: "#") || $0 == UInt8(ascii: "`") }) {
            let t = lines[i].trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") { inside.toggle(); continue }
            guard !inside, t.hasPrefix("#"), let m = t.firstMatch(of: /^(#{1,6})\s+(.*)$/) else { continue }
            out.append(Item(level: m.1.count, title: String(m.2), line: i))
        }
        return out
    }

    /// Posición, en caracteres, del principio de una línea.
    static func offset(ofLine line: Int, in text: String) -> Int {
        guard line > 0 else { return 0 }
        var n = 0
        for (i, c) in text.enumerated() where c == "\n" || c == "\r\n" {
            n += 1
            if n == line { return i + 1 }
        }
        return text.count
    }
}

/// Botón con los títulos de la nota. Sale a partir de dos: con uno no hay adónde saltar.
struct OutlineMenu: View {
    let text: String
    let go: (NoteOutline.Item, Int) -> Void

    var body: some View {
        let items = NoteOutline.items(text)
        if items.count > 1 {
            let top = items.map(\.level).min() ?? 1
            Menu {
                ForEach(Array(items.enumerated()), id: \.offset) { i, h in
                    Button(String(repeating: "    ", count: h.level - top) + String(MDParser.inline(h.title).characters)) { go(h, i) }
                }
            } label: { Image(systemName: "list.bullet.indent").accessibilityLabel("Índice de la nota") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(.secondary).help("Índice: saltar a un título")
        }
    }
}
