import Foundation

/// Órdenes cortas que se escriben en ⌘K: «peso 105,5», «dormí 7,5 ayer», «pinchazo hoy», «compra leche, huevos»…
enum QuickCommand: Equatable {
    case weight(Double, Date)
    case sleep(Double, Date)
    case injection(Date)
    /// Todo lo que se entendió de la frase (fecha, hora, duración, repetición, prioridad, sin aviso): se guarda con
    /// `Store.addTask(_:)`, como las demás entradas rápidas, para que nada se pierda por el camino.
    case task(NaturalDate.ParsedTask)
    case idea(String)
    case diary(String)
    case appointment(String, Date, Int?)               // texto, fecha, hora
    case measure(String, Double, Date)
    case shopping([String])
    case renta(RentaDraft)

    /// Lo que va a hacer, para enseñarlo antes de ejecutarlo.
    var summary: String {
        func day(_ d: Date) -> String { d == DayKey.today() ? "hoy" : shortDate(d) }
        switch self {
        case .weight(let kg, let d): return "Registrar peso \(MD.formatNumber(kg, comma: true)) kg (\(day(d)))"
        case .sleep(let h, let d): return "Anotar sueño \(MD.formatNumber(h, comma: true)) h (\(day(d)))"
        case .injection(let d): return "Registrar pinchazo o toma (\(day(d)))"
        case .task(let p):
            // Solo con hora, es para hoy (como en `addTask`).
            let d = p.date ?? (p.time != nil ? DayKey.today() : nil)
            return "Tarea «\(p.text)»" + (d.map { " para \(day($0))" } ?? "") + (p.time.map { " a las \(TimeOfDay.text($0))" } ?? "")
                + (p.duration.map { " · \(TaskDuration.human($0))" } ?? "") + (p.muted ? " · sin aviso" : "")
                + (p.recurrence.map { " · \(Recurrence.describe($0))" } ?? "") + (p.priority == 3 ? " · urgente" : "")
        case .idea(let t): return "Guardar idea «\(t)»"
        case .diary(let t): return "Añadir a la nota de hoy: «\(t)»"
        case .appointment(let t, let d, let h): return "Cita «\(t)» el \(day(d))" + (h.map { " a las \(TimeOfDay.text($0))" } ?? "")
        case .measure(let f, let v, let d): return "Medida de \(f.lowercased()): \(MD.formatNumber(v, comma: true)) (\(day(d)))"
        case .renta(let r): return "Renta: \(r.concept), \(r.planText ?? Renta.text(r.amount)) (\(day(r.date)))"
        case .shopping(let items): return "Añadir a la compra: \(items.joined(separator: ", "))"
        }
    }

    private static let measureFields = ["cintura": "Cintura", "cadera": "Cadera", "pecho": "Pecho", "brazo": "Brazo", "muslo": "Muslo", "grasa": "Grasa"]

    static func parse(_ raw: String, today: Date = DayKey.today()) -> QuickCommand? {
        let text = raw.trimmingCharacters(in: .whitespaces)
        guard let space = text.firstIndex(of: " ") else {
            // órdenes sin argumento
            switch MD.fold(text) {
            case "pinchazo", "pinche", "inyeccion": return .injection(today)
            default: return nil
            }
        }
        let verb = MD.fold(String(text[..<space]))
        let arg = String(text[text.index(after: space)...]).trimmingCharacters(in: .whitespaces)
        guard !arg.isEmpty else { return nil }

        /// Primer número del argumento (admite coma decimal) y el resto como posible fecha, que ya ha pasado: «peso 80 el lunes» es
        /// del último lunes, y «peso 80 mañana» no es un registro.
        func numberAndDate() -> (Double, Date)? {
            let parts = arg.split(separator: " ", maxSplits: 1).map(String.init)
            guard let first = parts.first, first.range(of: #"^[0-9]+([.,][0-9]+)?$"#, options: .regularExpression) != nil, let n = MD.number(first) else { return nil }
            let rest = parts.count > 1 ? parts[1] : ""
            return NaturalDate.extractPast(rest, today: today).map { (n, $0.date) }
        }

        switch verb {
        case "peso", "pese", "kg":
            guard let (kg, d) = numberAndDate(), (30...400).contains(kg) else { return nil }
            return .weight(kg, d)
        case "sueno", "dormi", "dormido":
            guard let (h, d) = numberAndDate(), h > 0, h <= 16 else { return nil }
            return .sleep(h, d)
        case "pinchazo", "pinche", "inyeccion":
            guard let p = NaturalDate.extractPast(arg, today: today), p.text.isEmpty else { return nil }
            return .injection(p.date)
        case "tarea", "t", "todo", "recordar", "recuerdame":
            let p = NaturalDate.extractTask(arg, today: today)
            guard !p.text.isEmpty else { return nil }
            return .task(p)
        case "renta", "irpf", "desgravar": return RentaDraft.parse(arg, today: today).map { .renta($0) }
        case "idea": return .idea(arg)
        case "nota", "diario", "apunta", "apunte": return .diary(arg)
        case "cita", "medico":
            let p = NaturalDate.extractDateTime(arg, today: today)
            guard !p.text.isEmpty else { return nil }
            return .appointment(p.text, p.date ?? today, p.time)
        case "compra", "comprar", "lista":
            // «comprar regalo para el 15 de noviembre» es una tarea con fecha, no un artículo de la lista.
            if verb == "comprar", NaturalDate.extract(arg, today: today).date != nil { return nil }
            let items = Shopping.pieces(arg)
            return items.isEmpty ? nil : .shopping(items)
        default:
            if let field = measureFields[verb], let (v, d) = numberAndDate(), v > 0 { return .measure(field, v, d) }
            return nil
        }
    }
}

// MARK: - Lista de la compra

struct ShoppingItem: Identifiable, Equatable {
    var line: Int
    var raw: String
    var text: String
    var done: Bool
    var category: String
    var id: Int { line }
}

enum Shopping {
    static var file: String { VaultPath.compra }
    /// Secciones de una lista nueva, como los pasillos del súper. Se añaden más al apuntar en otra.
    static let defaultCategories = ["Fruta y verdura", "Carne y pescado", "Lácteos y huevos", "Despensa", "Congelados", "Bebidas", "Limpieza y hogar", "Higiene", "Otros"]

    static var template: String {
        "---\ntipo: compra\ntags:\n  - compra\n---\n\n# Lista de la compra\n\n> Se marca al comprar. «Vaciar comprados» quita lo que ya tienes.\n\n"
            + defaultCategories.map { "## \($0)\n" }.joined(separator: "\n") + "\n---\n"
    }

    static func parse(_ text: String) -> [ShoppingItem] {
        let lines = MD.lines(text)
        let fence = MD.fenced(lines)
        var category = "Otros"
        var out: [ShoppingItem] = []
        for (i, l) in lines.enumerated() where !fence.contains(i) {
            if l.hasPrefix("## ") { category = String(l.dropFirst(3)).trimmingCharacters(in: .whitespaces); continue }
            guard let m = l.firstMatch(of: /^- \[([ xX])\] (.+)$/) else { continue }
            let t = String(m.2).replacingOccurrences(of: #"\s*\[completion::[^\]]*\]"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { out.append(ShoppingItem(line: i, raw: l, text: t, done: m.1 != " ", category: category)) }
        }
        return out
    }

    /// Los artículos de una frase: «leche 1,5 l, pan y huevos» son tres. La coma entre dos cifras es decimal.
    static func pieces(_ text: String) -> [String] {
        text.replacingOccurrences(of: " y ", with: "\n").replacingOccurrences(of: #"(?<![0-9]),|,(?![0-9])"#, with: "\n", options: .regularExpression)
            .split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Una lista pegada con un artículo por línea son varios artículos (sin la viñeta que traiga), no uno con saltos dentro.
    static func split(_ items: [String]) -> [String] {
        items.flatMap { $0.split(whereSeparator: \.isNewline).map { $0.replacing(/^\s*(?:[-*+•]\s+)?(?:\[[ xX]\]\s+)?/, with: "") } }
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Añade artículos bajo una categoría (la crea si falta) sin repetir los que ya están. Con `rebuy`, uno que estaba marcado como
    /// comprado vuelve a quedar pendiente, en su sitio. Devuelve el texto y cuántos añadió.
    static func addItems(_ text: String, items: [String], category: String, rebuy: Bool = false) -> (text: String, added: Int) {
        var lines = MD.lines(text)
        let current = parse(text)
        let existing = Set(current.map { MD.fold($0.text) })
        var again = 0
        if rebuy {
            let wanted = Set(split(items).map { MD.fold($0) }), pending = Set(current.filter { !$0.done }.map { MD.fold($0.text) })
            var seen = pending
            for i in current where i.done && wanted.contains(MD.fold(i.text)) && seen.insert(MD.fold(i.text)).inserted {
                lines[i.line] = "- [ ] \(i.text)"
                again += 1
            }
        }
        var fresh: [String] = []
        for t in split(items) {
            let cap = t.prefix(1).uppercased() + t.dropFirst()
            if !t.isEmpty, !existing.contains(MD.fold(t)), !fresh.contains(where: { MD.fold($0) == MD.fold(t) }) { fresh.append(cap) }
        }
        guard !fresh.isEmpty else { return again > 0 ? (lines.joined(separator: "\n"), again) : (text, 0) }
        let new = fresh.map { "- [ ] \($0)" }
        if let r = MD.section(lines, containing: category), let head = (0..<lines.count).first(where: { lines[$0].hasPrefix("## ") && MD.fold(lines[$0]).contains(MD.fold(category)) }) {
            let last = r.last(where: { lines[$0].hasPrefix("- [") }) ?? head
            lines.insertClamped(contentsOf: new, at: last + 1)
        } else {
            // sección nueva antes del pie (no antes del cierre del encabezado YAML, que también es «---»)
            var at = lines.count
            let header = lines.first == "---" ? lines.dropFirst().firstIndex(of: "---") ?? 0 : 0
            if let hr = lines.lastIndex(of: "---"), hr > header { at = hr }
            lines.insertClamped(contentsOf: ["## \(category)"] + new + [""], at: at)
        }
        return (lines.joined(separator: "\n"), fresh.count + again)
    }

    static func clearDone(_ text: String) -> String {
        let lines = MD.lines(text)
        let fence = MD.fenced(lines)
        return lines.enumerated().filter { i, l in fence.contains(i) || l.range(of: #"^- \[[xX]\] "#, options: .regularExpression) == nil }.map(\.element).joined(separator: "\n")
    }

    static func uncheckAll(_ text: String) -> String {
        MD.lines(text).map { $0.range(of: #"^- \[[xX]\] "#, options: .regularExpression) != nil ? "- [ ] " + $0.dropFirst(6) : $0 }.joined(separator: "\n")
    }

    /// Categorías y artículos de la sección «Lista de la compra» de la nota Menú y compra (`- **Proteína:** pollo, pavo…`).
    static func fromMenu(_ menu: String) -> [(category: String, items: [String])] {
        let lines = MD.lines(menu)
        guard let r = MD.section(lines, containing: "Lista de la compra") else { return [] }
        return r.compactMap { i in
            guard let m = lines[i].firstMatch(of: /^- \*\*([^*:]+):\*\*\s*(.+)$/) else { return nil }
            let items = String(m.2).replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ";", with: ",")
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return items.isEmpty ? nil : (String(m.1).trimmingCharacters(in: .whitespaces), items)
        }
    }
}
