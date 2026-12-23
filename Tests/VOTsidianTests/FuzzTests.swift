import Foundation
import Testing
@testable import VOTsidian

// MARK: - Fuzz: ninguna nota, por rara que sea, debe cerrar la app
//
// Un cierre (índice fuera de rango, `!` sobre nil, `Int(Double)` enorme) mata todo el proceso de tests, así que basta con que
// estas pruebas terminen. La semilla es fija: si alguna falla, falla siempre y se puede reproducir.

private struct Rng: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// `VOT_FUZZ=20 VOT_FUZZ_SEED=3 swift test --filter FuzzTests`: 20 veces más casos y otra semilla, para buscar a fondo.
private let scale = Int(ProcessInfo.processInfo.environment["VOT_FUZZ"] ?? "") ?? 1
private let seed = UInt64(ProcessInfo.processInfo.environment["VOT_FUZZ_SEED"] ?? "") ?? 0

private let fragments: [String] = [
    "---", "---\ntipo: x\nnombre: \"sin cerrar\n", "---\npeso_inicial_kg: abc\nobjetivo_peso_kg: -1\nfecha_inicio: 99/99/9999\n---", "---\nkm: 1e9\nnombre:\nobjetivo_anual: -4\n---",
    "# Título", "## Fechas", "## Mantenimiento", "## Repostajes", "## Servicios", "## Pagos", "## Equipaje", "### Casa", "##", "#", "####### siete", "## Movimientos", "## Partidas", "## Ingresos",
    "| Fecha | Peso (kg) | Notas |", "| Qué | Vence | Notas |", "| Fecha | Km | Qué | Taller | Coste | Cada (km) | Cada (meses) |", "| Servicio | Importe | Cada | Próximo cobro | Partida | Estado |",
    "| Préstamo | Pendiente | Cuota | Día | Hasta |", "| Título | Autor | Estado | Empezado | Terminado | Nota | Páginas |", "| Destino | Salida | Vuelta | Presupuesto | Estado |",
    "| Partida | Previsto | Tipo | Pagado | Día | Cada | Desde |", "| Medicamento | Dosis | Forma | Cada | Horas | Desde | Hasta |", "| Hábito | L | M | X | J | V | S | D | Criterio |",
    "| :--- | :---: | ---: |", "|---|", "| --- |", "| 2026-10-01 | 80 | x |", "| 01/10/2026 | 80,5 |", "| 2026-10-01 | Coche | 500 | |", "|", "||", "| a | b", "a | b |", "| \\| | x |", "| | | |",
    "| 31/02/2026 | 1e999 | |", "| Netflix | 12,99 € | Mensual | 2026-01-15 | | Activa | |", "| Dune | Herbert | Terminado | 2026-01-01 | 2026-01-20 | ⭐⭐⭐ | 600 |", "| Lisboa | 2026-12-01 | 2026-12-05 | 800 € | Reservado | |",
    "| 2026-10-01 | 114.100 | 30 | 47,40 € |", "| 2026-01-10 | 100.000 | Aceite | Taller | 180 € | 15.000 | 12 |", "| Coche | 6.000 € | 500 € | 15 | | Préstamo | |",
    "- [ ] tarea 📅 2026-10-01", "- [x] hecha ✅ 2026-10-01 [completion:: 2026-10-02]", "- [ ] 🔁 every 0 days", "- [ ] ⏫ 📅 9999-99-99", "* [ ] x", "1. [ ] y", "- [ ]", "- [x]x", "- [ ] 📅 2026-02-30", "- [ ] 🔁 every month when done 📅 2026-01-31", "- [ ] cita 📅 2026-11-02 ⏰ 17:30", "- [ ] mal ⏰ 99:99 📅 2026-11-02", "- [ ] ⏰ 9:05", "- [ ] largo ⏱ 99h99m", "- [ ] ⏱️ 30m", "- [ ] x ⏱ 0m ⏱ 1h", "- [ ] ⏱",
    "```", "```grafica\ntabla: X\ny: A,B\ntipo: tarta\n```", "```dataviewjs\nconst x = '| 1 | 2 |';\n```", "~~~", "> cita", "> [!note] aviso",
    "[[A]]", "![[B#C]]", "![[x.png]]", "[[", "]]", "[[a|b]]", "[[#]]", "[[A]] [[A]] [[A]]", "![[]]", "#etiqueta #otra/sub #123",
    "ñandú ✅ 🎉", "\u{200B}\u{202E}rtl", "e\u{0301}e\u{0301}", String(repeating: "a", count: 5000), String(repeating: "| x ", count: 400) + "|", "     ", "\t\t|\t|", "",
    "| ٢٠٢٦-١٠-٠١ | ٨٠ |", "| ２０２６-１０-０１ | ８０ |", "| २९/१०/२०२६ | 80 |", "- [ ] árabe 📅 ٢٠٢٦-١٠-٠١", "- [ ] mixta 📅 2026-١٠-01 ✅ ２０２６-１０-０２",
    "1.234,56", "-", "∞", "٣", "1/0", "99999999999999999999", "0,0000000000000000000001", "-0", "NaN", "0x10", "1,2,3", "12:60", "25:99",
]

private func randomNote(_ r: inout Rng) -> String {
    let n = Int.random(in: 1...45, using: &r)
    let sep = Bool.random(using: &r) ? "\n" : "\r\n"
    return (0..<n).map { _ in fragments.randomElement(using: &r)! }.joined(separator: sep)
}

/// Una nota de verdad, rota: líneas borradas, repetidas, cambiadas de sitio o cortadas por la mitad.
private func mutate(_ text: String, _ r: inout Rng) -> String {
    var lines = text.components(separatedBy: "\n")
    for _ in 0..<Int.random(in: 1...6, using: &r) where !lines.isEmpty {
        let i = Int.random(in: 0..<lines.count, using: &r)
        switch Int.random(in: 0..<6, using: &r) {
        case 0: lines.remove(at: i)
        case 1: lines.insert(lines[i], at: i)
        case 2: lines.swapAt(i, Int.random(in: 0..<lines.count, using: &r))
        case 3: lines[i] = String(lines[i].prefix(Int.random(in: 0...max(0, lines[i].count), using: &r)))
        case 4: lines.insert(fragments.randomElement(using: &r)!, at: i)
        default: lines[i] = lines[i].replacingOccurrences(of: "|", with: Bool.random(using: &r) ? "" : "||")
        }
    }
    return lines.joined(separator: "\n")
}

/// Pasa el texto por todos los lectores y por lo que se calcula con lo leído.
private func readEverything(_ t: String) {
    if let c = JSONCanvas.parse(t) { _ = (c.bounds, c.nodes.map { c.moving($0.id) }, JSONCanvas.moveNodes(t, to: ["x": CGPoint(x: 1e300, y: -.infinity)])) }
    _ = (Parse.weight(t), Parse.mascota(t), Parse.tasks(t, file: "x.md"), Parse.week(t, key: "2026-W01"), Parse.plan(t), Parse.milestones(t))
    _ = (WeeklyMenu.needs(t, list: Shopping.parse(t)), WeeklyMenu.dishes(t).map { WeeklyMenu.ingredients(of: $0.dish) }, Shopping.fromMenu(t))
    _ = (Parse.tables(t), Parse.people(t), Parse.listItems(t, section: "Fechas"), Parse.listItems(t, section: ""), Parse.medicationTables(t), Parse.casa(t), Measures.parse(t))
    let med = Parse.medicacion(t)
    _ = (med.main, med.active(), med.pending(), med.daysUntilNext, med.meds.map { (med.next(of: $0), med.daysUntil($0), med.taken($0, on: DayKey.today()), $0.frequencyText) })
    _ = (Parse.tasks(t, file: "x.md").map(\.text), Shopping.parse(t), Links.extract(t), MDParser.blocks(t), MD.frontmatter(t), MD.frontmatterList(t, key: "aliases"))
    _ = (NoteInfo.tags(t), NoteInfo.snippet(t), NoteInfo.wordCount(t), NoteInfo.aliases(t))
    let spec = NoteChart.spec(t)
    _ = (NoteChart.data(spec, tables: Parse.tables(t)), NoteChart.kind(t))
    let tasks = Parse.tasks(t, file: "x.md")
    let plan = DayPlan.build(day: DayKey.today(), tasks: tasks, agenda: [])
    _ = (DayPlan.columns(plan.blocks), DayPlan.autoSchedule(plan.unscheduled, around: plan.blocks, from: 0, until: 1440), plan.plannedMinutes)
    for s in t.components(separatedBy: "\n").prefix(40) { _ = (TaskDuration.parse(s), TaskDuration.find(in: s), NaturalDate.extractDuration(s), MDParser.inline(s), DayKey.date(s), DayKey.dmyDate(s), MD.number(s), Money.parse(s), Medication.every(s), Medication.times(s)) }
}

/// Pasa el texto por todos los editores, con líneas y nombres que a veces no existen.
private func editEverything(_ t: String, _ r: inout Rng) {
    let line = Int.random(in: -3...60, using: &r)
    let day = DayKey.today()
    let task = Parse.tasks(t, file: "x.md").first
    _ = Edit.addWeight(t, date: day, kg: 80, note: "n")
    _ = (Edit.addDose(t, date: day, dose: 0.5, site: "Brazo", note: "", med: "X"), Edit.addMascotaVisit(t, date: day, tipo: "Vacuna", detalle: "", proxima: day, coste: "4"))
    _ = (Edit.toggleHabit(t, habit: "Pasos", day: Int.random(in: -2...9, using: &r)), Edit.setAllHabits(t, day: Int.random(in: -2...9, using: &r), done: Bool.random(using: &r)))
    _ = (Edit.addInboxTask(t, task: "t", due: day, recurrence: "every week", priority: 2), Edit.addRow(t, section: "Fechas", cells: ["a", "b"]), Edit.appendToSection(t, section: "Fechas", line: "- x"))
    _ = (Edit.setSectionCell(t, section: "Fechas", line: line, expectFirst: "ITV", column: "Vence", value: "2026-01-01"), Edit.updateRow(t, line: line, expectFirst: "a", cells: ["x"]))
    _ = (Edit.deleteRow(t, line: line, expectFirst: "a"), Edit.insertTableRow(t, afterLine: line, cells: ["x", "y"]), Edit.toggleCheckbox(t, line: line, expect: "- [ ] x"), Edit.toggleCheckbox(t, line: line))
    _ = (Edit.deleteLine(t, raw: "- [ ] x", hint: line), Edit.setFrontmatter(t, key: "k", value: "v"), Edit.setFrontmatterList(t, key: "aliases", items: ["a", "b"]))
    _ = (Edit.renameLinks(t, old: "A", new: "B"), Edit.unlink(t, name: "A"), Edit.addRelated(t, links: ["A"]), Edit.linkMention(t, name: "A"), Edit.appendToSectionCreating(t, section: "Fechas", lines: ["x"]))
    _ = (Edit.setHabitTable(t, defs: [HabitDef(name: "A", criterion: "b")]))
    _ = (Edit.addMedication(t, Medication(name: "X", dose: "1 mg", form: "Pastilla", every: 1), current: nil), Edit.upgradeMedicationNote(t, current: Medication(name: "X", dose: "", form: "", every: 7)))
    if let task {
        _ = (Edit.setTask(t, task: task, done: true), Edit.completeRecurring(t, task: task), Edit.updateTask(t, task: task, newText: "z", due: day, priority: 1))
        _ = Edit.updateTask(t, task: task, newText: task.text, due: day, time: .some(Int.random(in: 0..<1440, using: &r)), duration: .some(Int.random(in: 5...1440, using: &r)))
    }
}

@Test func randomNotesNeverCrash() {
    var r = Rng(state: 20_261_024 &+ seed)
    for _ in 0..<(500 * scale) {
        let t = randomNote(&r)
        readEverything(t)
        editEverything(t, &r)
    }
}

@MainActor @Test func mutatedRealNotesNeverCrash() throws {
    var r = Rng(state: 7_777 &+ seed)
    let notes = [pesoFixture, medicacionFixture, casaFixture, weekFixture, mascotaFixture] + SampleTemplates.names.compactMap { _ in nil as String? }
    for note in notes {
        readEverything(note)
        for _ in 0..<(120 * scale) {
            let t = mutate(note, &r)
            readEverything(t)
            editEverything(t, &r)
        }
    }
}

@Test func randomLinesNeverCrashTheLineParsers() {
    var r = Rng(state: 99 &+ seed)
    let words = ["peso", "animo", "dormi", "gasto", "cuota", "libro", "tarea", "cita", "compra", "pinchazo", "cintura", "devolucion", "termine", "hoy", "mañana", "ayer", "el viernes", "el 29/10", "cada mes",
                 "cada 2 semanas", "25/11", "2026-02-30", "99999999999999999999", "el ٢٩", "en ٣ días", "٢٢ € cena", "２９/１０", "1,5", "-3", "€", "22 € cena con Ana", "0,0", "NaN", "inf", "⏫", "🔁", "📅", "#etiqueta", "carpeta:casa", "tipo:evento", "[[", "]]", "\u{202E}", "a las 17:30", "a las 5 de la tarde", "a las 9 y media", "sobre las 25:61", "a mediodía", "⏰ 17:30", "17:30", "a la 1", "menos cuarto", "de 10 a 11:30", "de 23 a 99", "durante 9999 min", "durante hora y media", "⏱ 1h30m", "de 0 a 0",
                 "esta semana", "la semana que viene", "este finde", "a fin de mes", "en 10 minutos", "dentro de 999 horas", "en 0 minutos", "en media hora"]
    for _ in 0..<(4000 * scale) {
        let s = (0..<Int.random(in: 1...7, using: &r)).map { _ in words.randomElement(using: &r)! }.joined(separator: Bool.random(using: &r) ? " " : "")
        _ = (QuickCommand.parse(s), NaturalDate.extract(s), NaturalDate.extractTask(s), NaturalDate.extractTime(s), NaturalDate.extractDateTime(s))
        let q = SearchQuery.parse(s)
        _ = (q, SearchEngine.matches(MD.fold(s), q), SearchEngine.bestLine(in: s, q), SearchEngine.highlight(s, q), CalendarEventSpec.Recurrence.parse(s), CalendarEventSpec.seconds(s), Recurrence.describe(s), Money.parse(s), MD.number(s))
        _ = (MD.fold(s), MD.cells(s), MD.rawCells(s), MD.escapeCell(s), DayKey.date(s), DayKey.dmyDate(s), Medication.every(s), Medication.times(s))
    }
}

// MARK: Regresiones de lo que encontró el fuzz

@Test func naturalDatesSurviveTextWhoseFoldingChangesLength() throws {
    let today = try #require(DayKey.date("2026-10-23"))
    let tomorrow = DayKey.adding(days: 1, to: today)
    // «ñ» descompuesta (n + tilde suelta), como al pegar desde un PDF
    #expect(NaturalDate.extract("pagar man\u{0303}ana", today: today).date == tomorrow && NaturalDate.extract("pagar man\u{0303}ana", today: today).text == "pagar")
    // banderas, emojis compuestos y ß delante de la fecha: las posiciones siguen cuadrando
    for prefix in ["🇪🇸", "👨‍👩‍👧", "🧑🏽‍💻", "straße", "ﬁnanzas", "e\u{0301}\u{0301}"] {
        let r = NaturalDate.extract("\(prefix) mañana", today: today)
        #expect(r.date == tomorrow && r.text.hasPrefix(prefix.precomposedStringWithCanonicalMapping) && !r.text.contains("ñana"), "\(prefix)")
        #expect(NaturalDate.extract("llamar \(prefix) el 29/10", today: today).date == DayKey.date("2026-10-29"))
        #expect(NaturalDate.extractTask("regar \(prefix) cada semana", today: today).recurrence != nil)
    }
    #expect(NaturalDate.aligned("a🇪🇸B").utf16.count == "a🇪🇸B".utf16.count && NaturalDate.aligned("Ñandú").utf16.count == 5 && NaturalDate.aligned("Ñandú") == "nandu")
}

@Test func editsWithStaleOrNegativeLinesDoNothingInsteadOfCrashing() {
    let note = "| Partida | Previsto |\n| --- | --- |\n| Comida | 100 |\n\n## Movimientos\n\n| Fecha | Importe | Partida | Nota |\n| --- | --- | --- | --- |\n"
    #expect(Edit.toggleHabit("| Hábito | L | M |\n| --- | --- | --- |\n| Pasos | | |", habit: "Pasos", day: -1) == nil)
    #expect(Edit.updateRow(note, line: -2, expectFirst: "a", cells: ["b"]) == nil)
    #expect(Edit.deleteRow(note, line: 500, expectFirst: "a") == nil && Edit.toggleCheckbox("- [ ] a", line: -9) == nil)
    // un registro que es solo la cabecera, al final del archivo, acepta la primera fila
    let header = "## Registro\n\n| Fecha | Medicamento | Dosis | Zona | Notas |"
    #expect(Edit.addIntake(header, date: DayKey.today(), med: "X", dose: "1 mg", site: "", note: "", replaceSameDay: false)?.contains("1 mg") == true)
    var lines = ["a"]
    lines.insertClamped("b", at: 99); lines.insertClamped("c", at: -4); lines.insertClamped(contentsOf: ["d", "e"], at: 99)
    #expect(lines == ["c", "a", "b", "d", "e"])
}

// MARK: Una carpeta de notas hostil

@MainActor @Test func hostileVaultNeverBreaksTheStore() throws {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("hostil-\(UUID().uuidString)/V")
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    func write(_ rel: String, _ data: Data) throws {
        let u = dir.appendingPathComponent(rel)
        try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: u)
    }
    try write("Notas/Buena.md", Data("# Buena\nver [[Rota]] y [[Buena]]\n- [ ] tarea 📅 \(isoDay(1))\n".utf8))
    try write("Notas/Invalida.md", Data([0xFF, 0xFE, 0x00, 0xC3, 0x28, 0xA0, 0xA1, 0x23, 0x20, 0x68]))         // UTF-8 inválido
    try write("Notas/Bom.md", Data([0xEF, 0xBB, 0xBF]) + Data("---\ntipo: evento\nfecha_evento: \(isoDay(5))\n---\n# Con BOM\n".utf8))
    try write("Notas/Vacia.md", Data())
    try write("Notas/Enorme.md", Data(repeating: UInt8(ascii: "a"), count: 3_000_000) + Data("\n- [ ] al final\n".utf8))   // una línea de 3 MB
    try write("Notas/Windows.md", Data("# Win\r\n- [ ] crlf 📅 \(isoDay(2))\r\n| a | b |\r\n| - | - |\r\n".utf8))
    try write("Notas/ñandú 🇪🇸 e\u{0301}.md", Data("# Raro\n".utf8))
    try write("Notas/con\nsalto.md", Data("# Salto\n".utf8))
    try write("Notas/Nota 2.md", Data("# copia de conflicto\n".utf8))
    try write("Notas/.Oculta.md.icloud", Data("marcador".utf8))
    try write(".DS_Store", Data([0, 1, 2]))
    try write("Notas/sin-extension", Data("no es una nota".utf8))
    try write("Notas/foto.png", Data([0x89, 0x50, 0x4E, 0x47]))
    try fm.createDirectory(at: dir.appendingPathComponent("Notas/directorio.md"), withIntermediateDirectories: true)   // una carpeta que parece una nota
    try? fm.createSymbolicLink(at: dir.appendingPathComponent("Notas/bucle"), withDestinationURL: dir)                 // un enlace a sí misma
    try? fm.createSymbolicLink(at: dir.appendingPathComponent("Notas/roto.md"), withDestinationURL: dir.appendingPathComponent("no-existe.md"))
    var deep = "Hondo"
    for i in 0..<40 { deep += "/n\(i)" }
    try write("\(deep)/Fondo.md", Data("# Fondo\n".utf8))
    try write("Salud/Peso.md", Data("---\npeso_inicial_kg: abc\n---\n| Fecha | Peso (kg) |\n| - | - |\n| 99/99/9999 | x |\n| 01/10/2026 | 80 |\n".utf8))

    let store = Store(root: dir)
    let titles = Set(store.notes.map(\.name))
    #expect(titles.isSuperset(of: ["Buena", "Bom", "Vacia", "Enorme", "Windows", "Fondo", "Peso"]))
    #expect(store.tasks.contains { $0.text == "tarea" } && store.tasks.contains { $0.text == "crlf" })
    #expect(store.weight.records.count == 1)
    // todo lo que se calcula con lo leído aguanta
    _ = (store.alerts(), store.sidebarCounts(), store.brokenLinks(), store.agenda(from: DayKey.today(), to: DayKey.adding(days: 30, to: DayKey.today())), store.conflictCopies)
    _ = store.notes.map { (store.read($0.path).count, store.noteMeta[$0.path], store.outLinks[$0.path], store.backLinks[$0.path]) }
    let q = SearchQuery.parse("buena rota")
    _ = store.notes.filter { SearchEngine.matches(MD.fold(store.read($0.path)), q) }
    // escribir, copiar toda la carpeta y exportar tampoco se rompe
    #expect(store.edit("Notas/Buena.md") { $0 + "\nmás\n" })
    let out = fm.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString)")
    #expect(!(try store.exportData(to: out)).isEmpty)
    store.reload()
    #expect(store.notes.contains { $0.name == "Buena" })
}

// MARK: Deshacer devuelve la carpeta exactamente como estaba

/// Todos los archivos de la carpeta con su contenido (sin las carpetas vacías, que no cuentan).
private func snapshot(_ root: URL) throws -> [String: Data] {
    var out: [String: Data] = [:]
    let base = root.resolvingSymlinksInPath().path
    for case let u as URL in FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey])! {
        guard (try? u.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
        out[String(u.resolvingSymlinksInPath().path.dropFirst(base.count + 1))] = try Data(contentsOf: u)
    }
    return out
}

@MainActor @Test func everyOperationIsUndoneExactly() throws {
    let day = DayKey.today()
    let operations: [(String, (Store) -> Void)] = [
        ("peso", { $0.addWeight(date: day, kg: 79.5, note: "x") }),
        ("pinchazo", { $0.injectToday() }),
        ("dosis", { $0.addDose(date: day, dose: 0.5, site: "Brazo", note: "") }),
        ("mascota", { $0.addMascotaVisit(date: day, tipo: "Vacuna", detalle: "", proxima: nil, coste: "") }),
        ("todos los hábitos", { $0.setAllHabits(on: day, done: true) }),
        ("un hábito", { $0.toggleHabit(key: DayKey.weekKey(day), habit: "Pasos", day: 3) }),
        ("tarea", { $0.addTask("nueva", due: day, recurrence: "every week", priority: 2) }),
        ("completar", { s in if let t = s.tasks.first(where: { $0.text == "previa" }) { s.setTask(t, done: true) } }),
        ("subtarea", { s in if let t = s.tasks.first(where: { $0.text == "previa" }) { s.addSubtask(NaturalDate.extractTask("paso uno", today: day), to: t) } }),
        ("varias tareas", { s in s.addTask("segunda", due: nil); s.reschedule(s.tasks.filter { !$0.done }, to: day) }),
        ("borrar tareas", { s in s.changeTasks(s.tasks.filter { $0.text == "previa" }) { Edit.deleteTask($0, task: $1) } }),
        ("tarea en una nota", { $0.addTask(NaturalDate.extractTask("pintar mañana", today: day), in: "Notas/B.md") }),
        ("poner hora", { s in if let t = s.tasks.first(where: { $0.text == "previa" }) { s.schedule(t, on: day, at: 10 * 60) } }),
        ("duración", { s in if let t = s.tasks.first(where: { $0.text == "previa" }) { s.setDuration(t, 45) } }),
        ("ficha de tarea", { s in if let t = s.tasks.first(where: { $0.text == "previa" }) { var d = TaskDraft(t); d.text = "otra"; d.duration = 30; d.muted = true; s.save(d, for: t) } }),
        ("repartir el día", { s in s.addTask("sin hora", due: day); s.autoSchedule(s.dayPlan(day), from: 0, until: 24 * 60) }),
        ("idea", { $0.addIdea("una idea") }),
        ("diario", { $0.appendToDiary(day, text: "hoy") }),
        ("sueño", { $0.setDiaryValue(day, "sueno_h", 7) }),
        ("compra", { _ = $0.addShoppingSorted(["leche", "pan"]) }),
        ("plato del menú", { s in s.createMenu(); if let r = WeeklyMenu.table(s.read(WeeklyMenu.file))?.table.rows.first { s.setDish(line: r.line, day: "Lunes", column: 1, dish: "Pollo") } }),
        ("renta", { s in if let d = RentaDraft.parse("derrama 200 en 4 cuotas cada semestre", today: day) { s.addRenta(d) } }),
        ("nota nueva", { _ = $0.createNote(folder: "Casa", name: "Probando", template: "En blanco") }),
        ("propiedad", { $0.setProperty(VaultPath.peso, key: "objetivo_peso_kg", value: "70") }),
    ]
    for (name, op) in operations {
        let root = try syntheticVault()
        try "- [ ] previa 📅 \(isoDay(1))\n".write(to: root.appendingPathComponent("Notas/Previa.md"), atomically: true, encoding: .utf8)
        let store = Store(root: root)
        let before = try snapshot(store.root)
        let steps = store.undoStack.count
        op(store)
        let after = try snapshot(store.root)
        let made = store.undoStack.count - steps
        #expect(after != before, "«\(name)» no cambió nada")
        #expect(made >= 1 && made <= 3 && store.canUndo, "«\(name)» dejó \(made) pasos de deshacer")
        // Una operación puede dejar más de un paso (la nota de arranque que crea y luego su primer apunte): se deshacen todos.
        for _ in 0..<made { store.undo() }
        let restored = try snapshot(store.root)
        let differences = Set(restored.keys).symmetricDifference(before.keys).sorted() + restored.keys.filter { before[$0] != nil && before[$0] != restored[$0] }.sorted()
        #expect(restored == before, "deshacer «\(name)» no devolvió la carpeta a como estaba: \(differences)")
        // y repetirla desde ahí da lo mismo que la primera vez
        op(store)
        let again = try snapshot(store.root)
        let stable = again == after || ["diario", "sueño", "completar"].contains(name)   // llevan la hora o la fecha de hoy dentro
        #expect(stable, "repetir «\(name)» da otro resultado: \(Set(again.keys).symmetricDifference(after.keys).sorted() + again.keys.filter { after[$0] != nil && after[$0] != again[$0] }.sorted())")
    }
}

@Test func datesIgnoreDigitsFromOtherAlphabetsAndHugeOffsets() throws {
    for text in ["٢٠٢٦-١٠-٠١", "２０２６-１０-０１", "2026-١٠-01", "२०२६-१०-०१"] { #expect(DayKey.date(text) == nil, "\(text)") }
    for text in ["٢٩/١٠/٢٠٢٦", "２９/１０/２０２６", "29/١٠/2026"] { #expect(DayKey.dmyDate(text) == nil, "\(text)") }
    #expect(DayKey.date("2026-10-23") != nil && DayKey.dmyDate("23/10/2026") != nil)
    let today = DayKey.today()
    for text in ["llamar el ٢٩", "pagar en ٣ días", "cita ２９/１０", "tarea 2026-١٠-01", "revisar el ٣١ de octubre"] {
        _ = (NaturalDate.extract(text, today: today), NaturalDate.extractTask(text, today: today))
    }
    #expect(NaturalDate.extract("llamar el ٢٩", today: today).date == nil && NaturalDate.extract("pagar en 3 días", today: today).date == DayKey.adding(days: 3, to: today))
    // un número de días absurdo no cierra la app
    for days in [Int.max, Int.min, 1_000_000_000_000, -1_000_000_000_000, 0] { _ = DayKey.adding(days: days, to: today) }
    #expect(DayKey.adding(days: 5, to: today) == DayKey.calendar().date(byAdding: .day, value: 5, to: today))
}

// MARK: Todas las pantallas con notas rotas

@MainActor @Test func everyScreenRendersWithBrokenNotes() throws {
    let fixtures: [String: String] = [
        VaultPath.peso: pesoFixture, VaultPath.medicacion: medicacionFixture, VaultPath.casa: casaFixture, VaultPath.mascota: mascotaFixture,
        Renta.file(Renta.year(DayKey.today())): rentaFixture,
        "\(VaultPath.revisiones)/Revisión semanal \(DayKey.weekKey(Date())).md": weekFixture,
        // Las calorías con unidad no cambian: así el % de cada macro sale absurdo (si todo fuera igual, saldría 100 %).
        VaultPath.plan: "---\nkcal_objetivo: 1800 kcal\nproteina_g: 175\ncarbohidratos_g: 130\ngrasas_g: 50\n---\n\n# Plan nutricional\n",
    ]
    let others = [VaultPath.plan, VaultPath.medico, VaultPath.compra, VaultPath.moda, VaultPath.personas, VaultPath.documentos,
                  VaultPath.inbox, VaultPath.medidas, VaultPath.proyecto, "Diario/\(DayKey.string(DayKey.today())).md"]
    for round in 0..<6 {
        var r = Rng(state: 31_337 &+ UInt64(round) &+ seed)
        var files: [String: String] = [:]
        for (rel, text) in fixtures { files[rel] = round == 0 ? text : mutate(mutate(text, &r), &r) }
        for rel in others { files[rel] = randomNote(&r) }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("rotas-\(UUID().uuidString)/V")
        for (rel, text) in files {
            let u = dir.appendingPathComponent(rel)
            try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: u, atomically: true, encoding: .utf8)
        }
        let store = Store(root: dir)
        store.createSampleTemplates()
        try renderAllScreens(store)
        _ = (store.alerts(), store.sidebarCounts(), store.agenda(from: DayKey.today(), to: DayKey.adding(days: 60, to: DayKey.today())), store.reminderSources())
        _ = ICS.events(store.reminderSources(), plan: ReminderPlan()).map(CalendarEventSpec.init)
    }
}

// MARK: Números absurdos en las tablas

@MainActor @Test func absurdNumbersNeverCloseTheApp() throws {
    // `Double` acepta «nan», «inf» y «1e999»: un importe así cerraba la app al pasarlo a `Int`, y uno de cientos de cifras, una gráfica.
    for s in ["nan", "inf", "-inf", "1e999", "infinity", String(repeating: "9", count: 400)] { #expect(Money.parse(s) == 0) }
    #expect(MD.number(String(repeating: "9", count: 400)) == nil)
    #expect(Money.parse("1.234,50 €") == 1234.5 && Money.parse("-12,5") == -12.5 && Money.parse("40") == 40)

    let fixtures: [String: String] = [
        VaultPath.peso: pesoFixture, VaultPath.medicacion: medicacionFixture, VaultPath.casa: casaFixture, VaultPath.mascota: mascotaFixture,
        Renta.file(Renta.year(DayKey.today())): rentaFixture,
        "\(VaultPath.revisiones)/Revisión semanal \(DayKey.weekKey(Date())).md": weekFixture,
        // Las calorías con unidad no cambian: así el % de cada macro sale absurdo (si todo fuera igual, saldría 100 %).
        VaultPath.plan: "---\nkcal_objetivo: 1800 kcal\nproteina_g: 175\ncarbohidratos_g: 130\ngrasas_g: 50\n---\n\n# Plan nutricional\n",
    ]
    for value in ["nan", "inf", "-1e999", String(repeating: "9", count: 24), "-" + String(repeating: "9", count: 24),
                  String(repeating: "9", count: 300), String(repeating: "9", count: 400),
                  // Diminutos: dividir por ellos da cocientes que no caben en un `Int` (fondo de emergencia, % de ahorro).
                  "0," + String(repeating: "0", count: 20) + "1", "-0," + String(repeating: "0", count: 20) + "1"] {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("absurdos-\(UUID().uuidString)/V")
        for (rel, text) in fixtures {
            // Cada número de una celda (no las fechas) pasa a ser el valor absurdo.
            // Y cada propiedad numérica del encabezado («proteina_g: 175»): un número de 24 cifras ahí cerraba Nutrición.
            let t = text.replacingOccurrences(of: #"\|\s*[0-9]+(?:[.,][0-9]+)?\s*(€|km|kg|g|h)?\s*(?=\|)"#, with: "| \(value) $1 ", options: .regularExpression)
                .replacingOccurrences(of: #"(?m)^([a-z_]+):[ \t]*[0-9]+(?:[.,][0-9]+)?[ \t]*$"#, with: "$1: \(value)", options: .regularExpression)
            let u = dir.appendingPathComponent(rel)
            try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try t.write(to: u, atomically: true, encoding: .utf8)
        }
        let store = Store(root: dir)
        try renderAllScreens(store)
        _ = (store.alerts(), store.sidebarCounts(), store.agenda(from: DayKey.today(), to: DayKey.adding(days: 60, to: DayKey.today())))
        _ = ICS.events(store.reminderSources(), plan: ReminderPlan()).map(CalendarEventSpec.init)
    }
}

// MARK: El lector de números rápido da lo mismo que el de antes

/// `MD.number` tal como era, con expresión regular (solo cifras ASCII, como ahora).
private func referenceNumber(_ s: String) -> Double? {
    guard let m = s.firstMatch(of: /-?[0-9]+(?:[.,][0-9]+)*/) else { return nil }
    var t = String(m.0)
    let commas = t.filter { $0 == "," }.count, dots = t.filter { $0 == "." }.count
    if commas > 0, dots > 0 {
        let decimal: Character = t.lastIndex(of: ",")! > t.lastIndex(of: ".")! ? "," : "."
        t = t.filter { $0 != (decimal == "," ? "." : ",") }.replacingOccurrences(of: ",", with: ".")
    } else if dots > 1 || commas > 1 {
        t = t.replacingOccurrences(of: dots > 1 ? "." : ",", with: "")
    } else {
        t = t.replacingOccurrences(of: ",", with: ".")
    }
    return Double(t)
}

@Test func fastNumberParserMatchesTheOldOne() {
    var r = Rng(state: 4242 &+ seed)
    let pieces = ["1", "23", "456", "7.890", "1,5", ".", ",", "-", "--", " ", "€", "kg", "a", "1.234,56", "1,234.56", "1.2.3", "1,,2", "..5", "5..", "-0", "ñ", "٣", "１", "e", "+", "0", "00", "%"]
    for _ in 0..<(20_000 * scale) {
        let s = (0..<Int.random(in: 0...6, using: &r)).map { _ in pieces.randomElement(using: &r)! }.joined()
        #expect(MD.number(s) == referenceNumber(s), "«\(s)»: \(String(describing: MD.number(s))) frente a \(String(describing: referenceNumber(s)))")
    }
    for s in ["105,5", "1.234,5", "1.234.567", "1,234.5", "-3", "a-5", "5-3", "12,99 €", "", "abc", "1e5"] { #expect(MD.number(s) == referenceNumber(s), "\(s)") }
}

// MARK: El atajo de MDParser.inline da lo mismo que el analizador

@Test func inlineMarkdownShortcutMatchesTheParser() {
    var r = Rng(state: 777 &+ seed)
    let pieces = ["texto", " ", "12,99 €", "2026-10-01", "**negrita**", "_cursiva_", "`código`", "[[Nota]]", "![[Foto.png]]", "[[Nota|alias]]", "[web](https://x.es)", "<b>", "~~tachado~~",
                  "\\*", "&amp;", "a*b", "snake_case", "ñandú", "🎉", "#etiqueta", "100%", "(nota)", "x > y", "- guion", "1. uno", "|", "https://x.es", "www.x.es", "ana@x.es", "mailto:a@b.c", "12:30", "x.es"]
    for _ in 0..<(3000 * scale) {
        let s = (0..<Int.random(in: 0...5, using: &r)).map { _ in pieces.randomElement(using: &r)! }.joined()
        #expect(MDParser.inline(s) == MDParser.parseInline(s), "«\(s)»")
        #expect(MDParser.inline(s) == MDParser.parseInline(s), "«\(s)» en caché")
    }
}

/// Frases cualquiera en la captura (también notas rotas pegadas enteras): nunca falla, y lo que entiende se puede guardar.
@Test func captureNeverCrashesOnRandomSentences() {
    var r = Rng(state: seed &+ 41)
    let words = ["peso", "compra", "cita", "tarea", "gasto", "idea", "nota", "dormí", "pinchazo", "libro", "terminé", "cuota", "cintura", "mañana", "el viernes",
                 "a las 17:30", "a las 25:99", "de 22 a 2", "durante 1h", "durante 99999 horas", "cada mes", "cada 0 días", "urgente", "🔕", "€", "22 €", "1e999 €",
                 "-5 euros", "nan €", "inf", "29/02/2027", "31/04", "en 99999 días", "hace 3 días", "ayer", "y", ",", " - ", "  ", "\n", "ñ", "٣", "١٠٠ €"]
    for _ in 0..<(400 * scale) {
        let s = Bool.random(using: &r) ? randomNote(&r) : (0..<Int.random(in: 1...8, using: &r)).map { _ in words.randomElement(using: &r)! }.joined(separator: " ")
        for tasksOnly in [false, true] {
            guard let g = Capture.interpret(s, defaultDay: Bool.random(using: &r) ? DayKey.today() : nil, tasksOnly: tasksOnly) else { continue }
            #expect(!g.chips.isEmpty && !g.destination.isEmpty)
            if tasksOnly, case .task = g.command {} else if tasksOnly { Issue.record("en un campo de tareas salió otra cosa: \(g.command)") }
        }
    }
}

/// El trozo de nota que enseña el panel: siempre el principio de la nota, cortado en un salto de línea y dentro de los límites.
@Test func notePeekHeadIsAlwaysAPrefix() {
    var r = Rng(state: seed &+ 43)
    var cases = (0..<(200 * scale)).map { _ in randomNote(&r) }
    cases += ["", "\n", String(repeating: "x", count: 100_000), String(repeating: "a\n", count: 300), String(repeating: "a\r\n", count: 300), String(repeating: "ñ🎉\n", count: 20_000)]
    for text in cases {
        let (head, cut) = NotePeek.head(text, maxLines: 50, maxBytes: 4000)
        #expect(text.utf8.starts(with: head.utf8))
        if cut == 0 { #expect(head == text) } else {
            #expect(head.utf8.count <= 8000 && head.utf8.filter { $0 == 10 }.count < 50)
            #expect(head.isEmpty || text.utf8.count > head.utf8.count)
        }
    }
    #expect(NotePeek.head("a\nb\nc\n", maxLines: 2).cut == 2 && NotePeek.head("a\nb\nc\n", maxLines: 2).text == "a\nb")
    #expect(NotePeek.head("a\nb", maxLines: 2).cut == 0)
}
