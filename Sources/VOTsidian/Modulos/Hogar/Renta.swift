import Foundation

// MARK: - Renta: gastos y papeles de cada año para la declaración
//
// Una nota por año (`Finanzas/Renta 2026.md`). Se apunta con una frase («derrama tejado 180,43 en 4 cuotas»): el importe, la
// fecha, la categoría y las cuotas salen solos. La app guarda y ordena; no calcula impuestos ni decide qué desgrava.

enum RentaCategory: String, CaseIterable, Identifiable {
    case comunidad = "Comunidad y derramas", impuestos = "IBI y tasas", vivienda = "Hipoteca y vivienda", obras = "Obras y mejoras"
    case seguros = "Seguros", alquiler = "Alquiler que pago", trabajo = "Sindicato y colegio profesional", donativos = "Donativos"
    case familia = "Familia y estudios", salud = "Salud", pension = "Plan de pensiones", otros = "Otros"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .comunidad: "building.2"
        case .impuestos: "building.columns"
        case .vivienda: "house"
        case .obras: "hammer"
        case .seguros: "shield"
        case .alquiler: "key"
        case .trabajo: "briefcase"
        case .donativos: "heart"
        case .familia: "figure.and.child.holdinghands"
        case .salud: "cross.case"
        case .pension: "banknote"
        case .otros: "tray"
        }
    }

    /// Para qué suele servir. Orientativo y sin cifras: los límites cambian cada año y según la comunidad autónoma.
    var hint: String {
        switch self {
        case .comunidad: "En tu vivienda habitual, por lo general no desgrava. Si la alquilas, suele ser gasto deducible por los días alquilados. Las derramas de mejora conviene guardarlas: pueden contar en el valor de compra si vendes."
        case .impuestos: "El IBI y las tasas suelen ser gasto deducible solo si alquilas la vivienda, por los días alquilados."
        case .vivienda: "La deducción por vivienda habitual es para compras anteriores a 2013 que ya se deducían. Los gastos de compra (notaría, registro, impuestos) guárdalos para cuando vendas."
        case .obras: "Hay deducciones por mejorar la eficiencia energética, con certificados y sin pagos en efectivo. Guarda factura y certificado de antes y de después."
        case .seguros: "El del hogar suele contar si alquilas la vivienda, o con la hipoteca de antes de 2013 si el banco lo exigía."
        case .alquiler: "Como inquilino: contratos anteriores a 2015 y deducciones de algunas comunidades autónomas. Guarda contrato y recibos."
        case .trabajo: "Las cuotas sindicales y las de un colegio profesional obligatorio se restan de los ingresos del trabajo. Suele haber que añadirlas a mano al borrador."
        case .donativos: "Desgravan los hechos a entidades acogidas a la ley de mecenazgo. Pide el certificado y revisa que salga en el borrador."
        case .familia: "Guardería, libros o estudios: depende de la edad de los hijos y de tu comunidad autónoma."
        case .salud: "Solo en algunas comunidades autónomas (gafas, dentista, seguro…). Pide factura y paga con tarjeta."
        case .pension: "Las aportaciones reducen la base, con un límite anual. El banco suele comunicarlas a Hacienda."
        case .otros: "Lo que no sepas dónde va. Guárdalo y decídelo al hacer la renta."
        }
    }

    /// Principios de palabra, ya plegados. Gana la primera categoría que coincida.
    private var stems: [String] {
        switch self {
        case .comunidad: ["comunidad", "derrama", "portero", "videoportero", "ascensor", "fachada", "administrador"]
        case .impuestos: ["ibi", "tasa", "basura", "vado", "plusvalia"]
        case .seguros: ["seguro", "poliza"]
        case .vivienda: ["hipoteca", "notari", "registro", "tasacion"]
        case .trabajo: ["sindica", "colegiad", "colegiacion", "afiliacion"]
        case .donativos: ["donativo", "donacion", "ong", "caritas", "unicef"]
        case .familia: ["guarderia", "colegio", "libro", "universidad", "matricula", "comedor", "academia"]
        case .salud: ["dentista", "medic", "gafas", "lentillas", "farmacia", "fisio", "clinica", "optica", "psicolog"]
        case .alquiler: ["alquiler"]
        case .pension: ["pension"]
        case .obras: ["obra", "reforma", "ventana", "caldera", "aislamiento", "placa", "solar", "aerotermia", "pintura", "pintar"]
        case .otros: []
        }
    }

    private static let guessOrder: [RentaCategory] = [.comunidad, .trabajo, .impuestos, .seguros, .vivienda, .donativos, .familia, .salud, .alquiler, .pension, .obras]

    static func guess(_ text: String) -> RentaCategory? {
        let words = MD.fold(text).split { !$0.isLetter && !$0.isNumber }
        return guessOrder.first { c in words.contains { w in c.stems.contains { $0 == "ong" || $0 == "ibi" ? w == $0 : w.hasPrefix($0) } } }
    }

    /// La de una celda de la nota, sin importar tildes ni mayúsculas; `nil` si es una propia.
    static func named(_ cell: String) -> RentaCategory? { allCases.first { MD.fold($0.rawValue) == MD.fold(cell) } }
}

struct RentaEntry: Identifiable, Equatable {
    var line: Int
    var cells: [String]
    var date: Date?
    var concept: String
    var category: String
    var amount: Double
    var receipt: String
    var note: String
    var id: Int { line }

    var receiptName: String? { Links.extract(receipt).first }
    /// «Derrama tejado (2/4)» → «Derrama tejado».
    var baseConcept: String { concept.replacing(/\s*\([0-9]+\/[0-9]+\)$/, with: "") }
    var isInstallment: Bool { concept.firstMatch(of: /\([0-9]+\/[0-9]+\)$/) != nil }
    /// La última de una serie: «(4/4)».
    var isLastInstallment: Bool { concept.firstMatch(of: /\(([0-9]+)\/([0-9]+)\)$/).map { $0.1 == $0.2 } ?? false }
}

struct RentaPaper: Identifiable, Equatable { var line: Int; var name: String; var done: Bool; var id: Int { line } }

struct RentaData: Equatable {
    var year: Int
    var entries: [RentaEntry] = []
    var papers: [RentaPaper] = []
    var filed: Date?

    var total: Double { entries.reduce(0) { $0 + $1.amount } }
    /// Cuotas con fecha futura: ya están apuntadas, pero aún no se han pagado.
    func upcoming(today: Date) -> [RentaEntry] { entries.filter { ($0.date ?? today) > today } }
    func missingReceipts(today: Date) -> [RentaEntry] { entries.filter { $0.receiptName == nil && ($0.date ?? today) <= today } }

    /// Categorías con apuntes, las de más importe primero, y sus apuntes del más antiguo al más nuevo.
    var groups: [(category: String, total: Double, entries: [RentaEntry])] {
        Dictionary(grouping: entries) { RentaCategory.named($0.category)?.rawValue ?? ($0.category.isEmpty ? RentaCategory.otros.rawValue : $0.category) }
            .map { c, list in (c, list.reduce(0) { $0 + $1.amount }, list.sorted { ($0.date ?? .distantPast, $0.line) < ($1.date ?? .distantPast, $1.line) }) }
            .sorted { ($1.1, $0.0) < ($0.1, $1.0) }
    }
}

enum Renta {
    /// «Finanzas/Renta.md» → «Finanzas/Renta 2026.md».
    static func file(_ year: Int) -> String { base + " \(year).md" }
    private static var base: String { let p = VaultPath.path("renta"); return p.hasSuffix(".md") ? String(p.dropLast(3)) : p }
    static func receipts(_ year: Int) -> String { VaultPath.beside("renta", "Justificantes \(year)") }

    static func year(of rel: String) -> Int? {
        let b = base
        guard rel.hasPrefix(b), rel.hasSuffix(".md") else { return nil }
        let y = rel.dropFirst(b.count).dropLast(3)
        guard y.count == 5, y.first == " " else { return nil }
        return Int(y.dropFirst()).flatMap { (2000...2100).contains($0) ? $0 : nil }
    }

    static func year(_ d: Date) -> Int { DayKey.calendar().component(.year, from: d) }

    /// Lo de un año se declara al siguiente, entre abril y junio.
    static func season(_ year: Int) -> String { "abril–junio de \(year + 1)" }

    private static let money: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency; f.currencyCode = "EUR"; f.locale = Locale(identifier: "es_ES")
        return f
    }()
    /// Con céntimos: aquí importan (`Money.format` redondea a euros).
    static func text(_ v: Double) -> String { money.string(from: NSNumber(value: v)) ?? MD.formatNumber(v, comma: true) + " €" }
    static func cell(_ v: Double) -> String { String(format: "%.2f", v).replacingOccurrences(of: ".", with: ",") }

    static let papers = ["Certificado de retenciones del trabajo", "Datos fiscales de la Agencia Tributaria", "Certificado de la comunidad (cuotas y derramas)",
                         "Certificados de los bancos", "Recibo del IBI (trae la referencia catastral)", "Certificados de donativos y cuotas"]

    static func template(_ year: Int) -> String {
        """
        ---
        tipo: renta
        anio: \(year)
        presentada:
        ---

        # Renta \(year)

        > Lo pagado en \(year) que puede servir para la declaración, que se presenta en \(season(year)). Se apunta con una frase desde la pantalla Renta o con «renta …» en ⌘K.

        ## Gastos

        | Fecha | Concepto | Categoría | Importe | Justificante | Notas |
        | :---- | :------- | :-------- | ------: | :----------- | :---- |

        ## Papeles

        | Papel | Lo tengo |
        | :---- | :------: |
        \(papers.map { "| \($0) |  |" }.joined(separator: "\n"))

        """
    }

    /// Texto para copiar al hacer la renta o mandar a la gestoría.
    static func summary(_ d: RentaData, today: Date = DayKey.today()) -> String {
        var out = ["Renta \(d.year): \(text(d.total)) en \(d.entries.count) \(d.entries.count == 1 ? "apunte" : "apuntes")"]
        for g in d.groups {
            out += ["", "\(g.category): \(text(g.total))"]
            out += g.entries.map { e in
                "- \(e.date.map(DayKey.dmy) ?? "sin fecha") · \(MDParser.plain(e.concept)) · \(text(e.amount))"
                    + ((e.date ?? today) > today ? " (sin pagar aún)" : e.receiptName == nil ? " (sin justificante)" : "")
            }
        }
        let missing = d.papers.filter { !$0.done }
        if !missing.isEmpty { out += ["", "Papeles que faltan:"] + missing.map { "- \($0.name)" } }
        return out.joined(separator: "\n") + "\n"
    }
}

extension Parse {
    static func renta(_ text: String, year: Int) -> RentaData {
        var d = RentaData(year: year)
        let meta = MD.frontmatter(text)
        d.filed = meta["presentada"].flatMap { DayKey.date($0) ?? DayKey.dmyDate($0) }
        for t in tables(text) {
            if t.col("importe") != nil {
                d.entries += t.rows.compactMap { r in
                    guard r.cells.contains(where: { !$0.isEmpty }) else { return nil }
                    let day = t.value(r, "fecha")
                    return RentaEntry(line: r.line, cells: r.cells, date: DayKey.date(day) ?? DayKey.dmyDate(day), concept: t.value(r, "concepto"),
                                      category: t.value(r, "categoria"), amount: Money.parse(t.value(r, "importe")), receipt: t.value(r, "justificante"), note: t.value(r, "notas"))
                }
            } else if t.col("papel") != nil, t.col("lo tengo") != nil {
                d.papers += t.rows.compactMap { r in
                    guard let n = r.cells.first, !n.isEmpty else { return nil }
                    return RentaPaper(line: r.line, name: n, done: !t.value(r, "lo tengo").isEmpty)
                }
            }
        }
        return d
    }
}

extension Edit {
    /// Cambia una celda de la fila que era `cells`. Si la nota cambió y la fila se movió, la busca; si hay dos iguales, no toca nada.
    static func setRowCell(_ text: String, line: Int, cells: [String], column: String, value: String) -> String? {
        var lines = MD.lines(text)
        var at = lines.indices.contains(line) && MD.isTable(lines[line]) && MD.cells(lines[line]) == cells ? line : nil
        if at == nil {
            let same = lines.indices.filter { MD.isTable(lines[$0]) && MD.cells(lines[$0]) == cells }
            if same.count == 1 { at = same[0] }
        }
        guard let at else { return nil }
        let head = MD.cells(lines[MD.tableHeaderLine(lines, containing: at)])
        guard let col = head.firstIndex(where: { MD.fold($0) == MD.fold(column) }) else { return nil }
        var row = cells
        while row.count <= col { row.append("") }
        row[col] = value
        lines[at] = rowString(row)
        return lines.joined(separator: "\n")
    }
}

// MARK: - De una frase a los apuntes

struct RentaDraft: Equatable {
    var concept: String
    var amount: Double
    var date: Date
    var category: RentaCategory
    /// Cuántos pagos (1: uno solo) y cada cuántos meses.
    var parts = 1
    var step = 1
    /// `amount` es el total y se reparte; si no, es lo que se paga cada vez.
    var split = true

    struct Payment: Equatable { var date: Date; var concept: String; var amount: Double }

    static let maxParts = 60

    /// Los pagos, uno por fila. El reparto cuadra al céntimo: lo que sobra va en el primero.
    var payments: [Payment] {
        let n = min(max(parts, 1), Self.maxParts)
        guard n > 1 else { return [Payment(date: date, concept: concept, amount: amount)] }
        let cents = (amount * 100).rounded(), each = split ? (cents / Double(n)).rounded(.down) : cents
        return (0..<n).map { i in
            Payment(date: DayKey.calendar().date(byAdding: .month, value: i * max(step, 1), to: date) ?? date, concept: "\(concept) (\(i + 1)/\(n))",
                    amount: (split && i == 0 ? cents - each * Double(n - 1) : each) / 100)
        }
    }

    static let stepNames = [1: "cada mes", 2: "cada 2 meses", 3: "cada trimestre", 6: "cada semestre", 12: "cada año"]

    /// «4 cuotas de 45,10 € cada trimestre», o `nil` con un solo pago.
    var planText: String? {
        guard parts > 1, let last = payments.last else { return nil }
        return "\(payments.count) cuotas de \(Renta.text(last.amount)) \(Self.stepNames[step] ?? "cada \(step) meses")"
    }

    /// Entiende «derrama tejado 180,43 en 4 cuotas», «comunidad 60 € cada mes», «ibi 312,40 el 5 de octubre». `context` es el título
    /// que tenía encima (una lista del diario); `history`, lo ya apuntado, para repetir la categoría que se eligió la otra vez.
    /// `nil` sin importe o sin concepto. `strict`: el número tiene que parecer dinero (céntimos o «€»), para no tomar cualquier cifra.
    static func parse(_ raw: String, today: Date = DayKey.today(), context: String = "", history: [RentaEntry] = [], strict: Bool = false) -> RentaDraft? {
        var text = Edit.oneLine(raw).precomposedStringWithCanonicalMapping
        text = text.replacing(/^\s*[-*+]\s+(?:\[[ xX]\]\s+)?/, with: "")

        /// Quita del texto lo primero que coincida y devuelve sus grupos.
        func cut(_ pattern: String) -> [String?]? {
            let folded = NaturalDate.aligned(text) as NSString
            guard let re = try? NSRegularExpression(pattern: pattern), let m = re.firstMatch(in: folded as String, range: NSRange(location: 0, length: folded.length)) else { return nil }
            let groups = (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? nil : folded.substring(with: m.range(at: $0)) }
            text = (text as NSString).replacingCharacters(in: m.range, with: " ")
            return groups
        }
        let number = #"(?:[0-9]{1,3}(?:\.[0-9]{3})+(?:,[0-9]{1,2})?|[0-9]+(?:[.,][0-9]{1,2})?)"#

        var parts = 1, step = 1, split = true, recurring = false, each: Double?
        if let g = cut(#"\b(?:en |a |son )?([0-9]{1,2}) (?:cuotas?|plazos?|pagos?)\b(?:,? (?:de |a )?("# + number + #")(?![0-9/.,-])(?: ?(?:€|euros?\b|eur\b))?)?"#) {
            parts = min(max(g[1].flatMap { Int($0) } ?? 1, 1), maxParts)
            each = g[2].map(Money.parse)
        }
        let shared = cut(#"\bse (?:reparten?|pagan?|dividen?)\b(?: (?:en|con|entre))?(?: (?:las?|los?))?"#) != nil
        if let g = cut(#"\b(?:(?:cada|al|por) (mes|trimestre|semestre)|(mensual|trimestral|semestral)(?:es|mente)?)\b"#) {
            let word = g[1] ?? g[2] ?? ""
            step = word.hasPrefix("tri") ? 3 : word.hasPrefix("sem") ? 6 : 1
            recurring = parts == 1
        }
        var amount = cut(#"(?<![0-9.,])("# + number + #") ?(?:€|euros?\b|eur\b)"#)?[1].map(Money.parse)
        if amount == nil { amount = cut(#"(?<![0-9.,/])((?:[0-9]{1,3}(?:\.[0-9]{3})+|[0-9]+),[0-9]{1,2})(?![0-9])"#)?[1].map(Money.parse) }
        if amount == nil, strict, each == nil { return nil }

        let when = NaturalDate.extractKind(text, today: today)
        text = when.text
        var date = when.date ?? today
        // Un gasto suelto ya está pagado: «el 5 de octubre» es el último, no el que viene. Las cuotas sí pueden empezar después.
        if date > today, parts == 1, !recurring {
            let cal = DayKey.calendar()
            switch when.kind {
            case .dayMonth: date = cal.date(byAdding: .year, value: -1, to: date) ?? date
            case .dayOfMonth: date = cal.date(byAdding: .month, value: -1, to: date) ?? date
            case .weekday: date = DayKey.adding(days: -7, to: date)
            default: break
            }
        }
        if amount == nil, each == nil { amount = cut(#"(?<![0-9.,/])([0-9]+(?:\.[0-9]{1,3})?)(?![0-9.,/]*[0-9])(?!.*[0-9])"#)?[1].map(Money.parse) }
        if amount == nil, let e = each { amount = e; split = false }
        guard let amount, amount > 0 else { return nil }

        if recurring {
            // «Se reparte en las trimestrales» es un total a trozos, durante un año; «60 € cada mes» se paga entero hasta diciembre.
            if shared { parts = 12 / step } else {
                split = false
                parts = max(1, (12 - DayKey.calendar().component(.month, from: date)) / step + 1)
            }
        }
        var concept = text.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        concept = concept.replacingOccurrences(of: #"(?i)(?:\s+(?:de|en|a|por|el|la|las|los|del|y))+\s*$"#, with: "", options: .regularExpression)
        concept = concept.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.-=·"))
        guard concept.contains(where: \.isLetter) else { return nil }
        let key = MD.fold(concept)
        let before = history.last { MD.fold($0.baseConcept) == key }.flatMap { RentaCategory.named($0.category) }
        return RentaDraft(concept: capitalizedFirst(concept), amount: amount, date: date,
                          category: before ?? RentaCategory.guess(context) ?? RentaCategory.guess(concept) ?? .otros, parts: parts, step: step, split: split)
    }
}

/// Un importe escrito en la nota de un día que aún no está en la renta.
struct RentaSuggestion: Identifiable, Equatable {
    var day: Date
    var raw: String
    var draft: RentaDraft
    var id: String { DayKey.string(day) + "|" + raw }

    /// Líneas con dinero de una nota del día. El título de encima («Derramas») da la categoría.
    static func find(_ text: String, day: Date, history: [RentaEntry] = []) -> [RentaSuggestion] {
        let lines = MD.lines(text)
        var start = 0
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") { start = end + 1 }
        var context = "", out: [RentaSuggestion] = []
        for raw in lines.dropFirst(start) {
            // La hora que pone la app («- 10:30 …») no es parte del gasto.
            let l = raw.replacing(/^\s*[-*+]\s+(?:[0-9]{2}:[0-9]{2}\s+)?/, with: "").trimmingCharacters(in: .whitespaces)
            if l.isEmpty || l == "---" { continue }
            let hasDigit = l.utf8.contains { $0 >= 48 && $0 <= 57 }
            if hasDigit, let d = RentaDraft.parse(l, today: day, context: context, history: history, strict: true) {
                out.append(RentaSuggestion(day: day, raw: l, draft: d))
            } else if !hasDigit { context = l.count <= 40 ? l : "" }
        }
        return out
    }

    /// Ya apuntado: hay un apunte que enlaza ese día con el mismo concepto o el mismo total.
    func isNoted(in entries: [RentaEntry]) -> Bool {
        let link = "[[\(DayKey.string(day))]]"
        let mine = entries.filter { $0.note.contains(link) }
        if mine.contains(where: { MD.fold($0.baseConcept) == MD.fold(draft.concept) }) { return true }
        let total = draft.payments.reduce(0) { $0 + $1.amount }
        return Dictionary(grouping: mine, by: \.baseConcept).values.contains { abs($0.reduce(0) { $0 + $1.amount } - total) < 0.005 }
    }
}

/// Un gasto del año anterior que en este ya tocaba y no está.
struct RentaMissing: Identifiable, Equatable {
    var concept: String
    var category: String
    /// Lo que se pagó la última vez y cuándo.
    var amount: Double
    var last: Date
    /// El mismo día, en el año que se mira.
    var day: Date
    /// Cada cuántos meses, si era algo que se repetía hasta diciembre (la comunidad).
    var step: Int?
    var id: String { "\(Renta.year(day))|\(MD.fold(concept))" }

    /// La frase que se deja escrita para revisarla: el importe suele cambiar de un año a otro.
    var phrase: String {
        "\(concept) \(Renta.cell(amount)) €" + (step.flatMap { [1: " cada mes", 3: " cada trimestre", 6: " cada semestre"][$0] } ?? "")
    }

    static func find(previous: RentaData, current: RentaData, today: Date = DayKey.today()) -> [RentaMissing] {
        let cal = DayKey.calendar(), have = Set(current.entries.map { MD.fold($0.baseConcept) })
        return Dictionary(grouping: previous.entries.filter { $0.date != nil }) { MD.fold($0.baseConcept) }.compactMap { key, list -> RentaMissing? in
            let list = list.sorted { $0.date! < $1.date! }
            guard !key.isEmpty, !have.contains(key), let first = list.first, let end = list.last,
                  let day = cal.date(byAdding: .year, value: current.year - previous.year, to: first.date!), day <= today else { return nil }
            // Una derrama que se terminó de pagar no vuelve; una cuota que llega a diciembre, sí.
            if end.isLastInstallment, cal.component(.month, from: end.date!) < 12 { return nil }
            var step: Int?
            if first.isInstallment, list.count > 1 { step = cal.dateComponents([.month], from: first.date!, to: list[1].date!).month }
            return RentaMissing(concept: first.baseConcept, category: end.category, amount: end.amount, last: end.date!, day: day, step: step)
        }.sorted { ($0.day, $0.concept) < ($1.day, $1.concept) }
    }
}

// MARK: - Store

extension Store {
    /// Los años con nota, más el actual.
    var rentaYears: [Int] { Set(rentas.keys).union([Renta.year(DayKey.today())]).sorted() }

    /// Todo lo apuntado, del año más antiguo al más nuevo.
    var rentaHistory: [RentaEntry] { rentas.sorted { $0.key < $1.key }.flatMap(\.value.entries) }

    /// En la campaña, el año que se declara; si no hay o ya se presentó, el actual.
    func rentaDefaultYear(today: Date = DayKey.today()) -> Int {
        let y = Renta.year(today)
        if let last = rentas[y - 1], last.filed == nil, (4...6).contains(DayKey.calendar().component(.month, from: today)) { return y - 1 }
        return y
    }

    /// Una fila por pago, cada una en la nota de su año (se crea si falta). Un solo deshacer.
    func addRenta(_ d: RentaDraft, note: String = "") {
        grouped {
            for (year, list) in Dictionary(grouping: d.payments, by: { Renta.year($0.date) }).sorted(by: { $0.key < $1.key }) {
                edit(Renta.file(year)) { text in
                    list.reduce(text) { t, p in
                        t.flatMap { Edit.addRow($0, section: "Gastos", cells: [DayKey.string(p.date), Edit.cellText(p.concept), d.category.rawValue, Renta.cell(p.amount), "", note]) }
                    }
                }
            }
        }
    }

    func setRenta(_ e: RentaEntry, year: Int, column: String, value: String) {
        edit(Renta.file(year)) { Edit.setRowCell($0, line: e.line, cells: e.cells, column: column, value: value) }
    }

    func togglePaper(_ p: RentaPaper, year: Int) {
        edit(Renta.file(year)) { Edit.setSectionCell($0, section: "Papeles", line: p.line, expectFirst: p.name, column: "Lo tengo", value: p.done ? "" : "✅") }
    }

    /// Copia la factura junto a la nota, con la fecha y el concepto en el nombre, y la enlaza en su fila.
    func attachReceipt(_ src: URL, to e: RentaEntry, year: Int) {
        let safe = String(MDParser.plain(e.concept).map { "/\\:|[]#^\n".contains($0) ? "-" : $0 }.prefix(60))
        let name = [e.date.map(DayKey.string), safe.isEmpty ? "Justificante" : safe].compactMap { $0 }.joined(separator: " ")
        let ext = src.pathExtension
        guard let dest = importFile(src, to: url(Renta.receipts(year)), as: ext.isEmpty ? name : name + "." + ext) else { return }
        setRenta(e, year: year, column: "Justificante", value: "[[\(dest.lastPathComponent)]]")
        reload()   // el adjunto nuevo entra en el índice, para poder abrirlo
    }

    /// Lo que hay en las notas del día de `year` con pinta de gasto y sin apuntar.
    func rentaSuggestions(_ year: Int, ignored: Set<String>) -> [RentaSuggestion] {
        let history = rentaHistory
        return notes.filter { $0.path.hasPrefix("Diario/\(year)-") }.sorted { $0.name > $1.name }.flatMap { n in
            DayKey.date(n.name).map { RentaSuggestion.find(read(n.path), day: $0, history: history) } ?? []
        }.filter { !ignored.contains($0.id) && !$0.isNoted(in: history) }
    }

    func rentaAlerts(today: Date) -> [Alert] {
        let y = Renta.year(today) - 1
        guard let d = rentas[y], d.filed == nil, let end = DayKey.make(y + 1, 6, 30), let start = DayKey.make(y + 1, 4, 1), today >= start, today <= end else { return [] }
        let n = DayKey.days(from: today, to: end)
        return [Alert(level: n <= 15 ? .urgent : .soon, icon: "eurosign.bank.building", text: "Renta \(y) sin presentar: el plazo suele acabar el 30 de junio (\(relativeDays(n)))", screen: .renta)]
    }
}

extension Edit {
    /// Texto para una celda: en una línea y con la barra escapada.
    static func cellText(_ s: String) -> String { oneLine(s).replacingOccurrences(of: "|", with: "\\|") }
}
