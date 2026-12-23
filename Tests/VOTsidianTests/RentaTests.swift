import Foundation
import Testing
@testable import VOTsidian

private let day = DayKey.date("2026-12-23")!
private func d(_ s: String) -> Date { DayKey.date(s)! }
private func p(_ s: String, context: String = "", strict: Bool = false) -> RentaDraft? { RentaDraft.parse(s, today: day, context: context, strict: strict) }

@Test func rentaUnderstandsAPhrase() throws {
    let a = try #require(p("derrama tejado 180,43 en 4 cuotas"))
    #expect(a.concept == "Derrama tejado" && a.amount == 180.43 && a.category == .comunidad && a.parts == 4 && a.step == 1 && a.date == day)
    #expect(a.payments.map(\.amount) == [45.13, 45.10, 45.10, 45.10] && a.payments[1].concept == "Derrama tejado (2/4)" && a.payments[1].date == d("2027-01-23"))
    #expect(try abs(#require(p("obra 100 en 3 cuotas")).payments.reduce(0) { $0 + $1.amount } - 100) < 0.001)
    let ibi = try #require(p("IBI 312,40 el 5 de octubre"))
    #expect(ibi.concept == "IBI" && ibi.amount == 312.4 && ibi.date == d("2026-10-05") && ibi.category == .impuestos && ibi.parts == 1)
    #expect(p("notaría 1.250,50 € 15/01")?.date == d("2026-01-15"))   // un gasto suelto ya está pagado: no es el enero que viene
    #expect(p("notaría 1.250,50 € 15/01")?.amount == 1250.5 && p("ventanas 1.250 euros")?.amount == 1250)
    #expect(p("cruz roja 30 ayer")?.date == d("2026-12-22") && p("sindicato 15")?.category == .trabajo && p("algo raro 9,99")?.category == .otros)
    let each = try #require(p("dentista 4 cuotas de 50 €"))
    #expect(each.amount == 50 && !each.split && each.payments.count == 4 && each.payments.allSatisfy { $0.amount == 50 } && each.concept == "Dentista")
    let monthly = try #require(RentaDraft.parse("comunidad 60 € cada mes", today: d("2026-10-01")))
    #expect(monthly.parts == 3 && !monthly.split && monthly.payments.map(\.date) == [d("2026-10-01"), d("2026-11-01"), d("2026-12-01")] && monthly.concept == "Comunidad")
    #expect(p("comunidad") == nil && p("60 €") == nil && p("") == nil && p("ibi 0") == nil)
}

@MainActor @Test func rentaReadsTheDiaryAsItWasWritten() throws {
    let text = Store.diaryTemplate(day) + "Llamar al banco \n\nDerramas\n\nTejado 180,43 4 cuotas 45\nAntena 120 euros se reparte en las trimestrales\nPortal 87,35\n\n- 10:30 llamar al 91\n- comprar 2 barras\n\n---\nRelacionado: [[Revisión semanal 2026-W52]]\n"
    let list = RentaSuggestion.find(text, day: day)
    #expect(list.map(\.draft.concept) == ["Tejado", "Antena", "Portal"], "\(list.map(\.draft))")
    #expect(list.allSatisfy { $0.draft.category == .comunidad })
    let tejado = list[0].draft, antena = list[1].draft
    #expect(tejado.amount == 180.43 && tejado.parts == 4 && tejado.split)
    #expect(antena.amount == 120 && antena.parts == 4 && antena.step == 3 && antena.payments.allSatisfy { $0.amount == 30 })
    #expect(list[2].draft.amount == 87.35 && list[2].draft.parts == 1)
}

@Test func rentaParsesItsNote() {
    let r = Parse.renta(rentaFixture, year: 2026)
    #expect(r.entries.count == 4 && r.papers.map(\.done) == [true, false] && r.filed == nil)
    #expect(r.upcoming(today: day).count == 1 && r.missingReceipts(today: day).map(\.concept) == ["Comunidad", "Raro"])
    #expect(r.groups.map(\.category) == ["IBI y tasas", "Comunidad y derramas", "Cosas mías"])
    #expect(Parse.renta(Renta.template(2026), year: 2026).papers.count == Renta.papers.count && Parse.renta(Renta.template(2026), year: 2026).entries.isEmpty)
    #expect(Renta.summary(r, today: day).contains("Comunidad · 60,00") && Renta.summary(r, today: day).contains("sin justificante"))
    #expect(Renta.year(of: Renta.file(2026)) == 2026 && Renta.year(of: "Finanzas/Renta.md") == nil && Renta.year(of: "Finanzas/Renta 2026 copia.md") == nil)
}

@Test func rentaCellEditsFindTheMovedRow() throws {
    let e = Parse.renta(rentaFixture, year: 2026).entries[1]
    let moved = rentaFixture.replacingOccurrences(of: "# Renta\n", with: "# Renta\n\nalgo más\n")
    let out = try #require(Edit.setRowCell(moved, line: e.line, cells: e.cells, column: "Justificante", value: "[[a.pdf]]"))
    #expect(Parse.renta(out, year: 2026).entries[1].receiptName == "a.pdf" && Parse.renta(out, year: 2026).entries[0].receiptName == "ibi.pdf")
    #expect(Edit.setRowCell(rentaFixture, line: e.line, cells: ["otra"], column: "Justificante", value: "x") == nil)
}

@MainActor @Test func rentaGoesToTheNoteOfEachYear() throws {
    let store = Store(root: try syntheticVault())
    let draft = try #require(RentaDraft.parse("derrama ascensor 200 en 4 cuotas cada trimestre", today: d("2031-08-10")))
    let steps = store.undoStack.count
    store.addRenta(draft, note: "[[2031-08-10]]")
    #expect(store.rentas[2031]?.entries.count == 2 && store.rentas[2032]?.entries.count == 2 && store.undoStack.count == steps + 1)
    #expect(store.rentas[2031]?.entries.first?.baseConcept == "Derrama ascensor")
    let s = RentaSuggestion(day: d("2031-08-10"), raw: "x", draft: draft)
    #expect(s.isNoted(in: store.rentaHistory))
    // la misma categoría que se eligió la otra vez
    let e = try #require(store.rentas[2031]?.entries.first)
    store.setRenta(e, year: 2031, column: "Categoría", value: RentaCategory.obras.rawValue)
    #expect(RentaDraft.parse("derrama ascensor 10", today: day, history: store.rentas[2031]!.entries.filter { $0.category == RentaCategory.obras.rawValue })?.category == .obras)
    // factura: se copia, se enlaza y se abre
    let src = FileManager.default.temporaryDirectory.appendingPathComponent("f-\(UUID().uuidString).pdf")
    try Data("pdf".utf8).write(to: src)
    let second = try #require(store.rentas[2031]?.entries.last)
    store.attachReceipt(src, to: second, year: 2031)
    let name = try #require(store.rentas[2031]?.entries.last?.receiptName)
    #expect(name.hasPrefix("2031-11-10 Derrama ascensor") && store.attachmentURL(name) != nil)
    let paper = try #require(store.rentas[2031]?.papers.first)
    store.togglePaper(paper, year: 2031)
    #expect(store.rentas[2031]?.papers.first?.done == true)
    // borrar la nota y volver a crearla igual no la deja vacía
    let rel = Renta.file(2032), text = store.read(rel)
    try FileManager.default.removeItem(at: store.url(rel)); store.reload()
    #expect(store.rentas[2032] == nil)
    try text.write(to: store.url(rel), atomically: true, encoding: .utf8); store.reload()
    #expect(store.rentas[2032]?.entries.count == 2)
}

@MainActor @Test func rentaSuggestsFromTheDiaryUntilNoted() throws {
    let store = Store(root: try syntheticVault())
    store.appendToDiary(day, text: "Portal 87,35")
    let s = try #require(store.rentaSuggestions(2026, ignored: []).first)
    #expect(s.draft.concept == "Portal" && store.rentaSuggestions(2026, ignored: [s.id]).isEmpty && store.rentaSuggestions(2025, ignored: []).isEmpty)
    store.addRenta(s.draft, note: "[[2026-12-23]]")
    #expect(store.rentaSuggestions(2026, ignored: []).isEmpty)
}

@MainActor @Test func rentaWarnsOnlyInTheCampaign() throws {
    let store = Store(root: try syntheticVault())
    let y = Renta.year(DayKey.today())
    func warns(_ s: String) -> Bool { store.rentaAlerts(today: d("\(y + 1)-" + s)).count == 1 }
    #expect(!warns("03-31") && warns("04-01") && warns("06-30") && !warns("07-01"))
    #expect(store.rentaDefaultYear(today: d("\(y + 1)-05-10")) == y && store.rentaDefaultYear(today: d("\(y + 1)-09-10")) == y + 1)
    store.setProperty(Renta.file(y), key: "presentada", value: "\(y + 1)-05-02")
    #expect(!warns("05-10") && store.rentaDefaultYear(today: d("\(y + 1)-05-10")) == y + 1)
}

@Test func rentaFromTheCommandBar() throws {
    guard case .renta(let r)? = QuickCommand.parse("renta ibi 312,40", today: day) else { Issue.record("no se entendió"); return }
    #expect(r.amount == 312.4 && r.category == .impuestos)
    #expect(QuickCommand.parse("renta", today: day) == nil && QuickCommand.parse("renta mirar papeles", today: day) == nil)
}

@Test func rentaMissesWhatWasNotedLastYear() throws {
    func data(_ year: Int, _ rows: [(String, String, String)]) -> RentaData {
        Parse.renta(rows.reduce(Renta.template(year)) { Edit.addRow($0, section: "Gastos", cells: [$1.0, $1.1, "Otros", $1.2, "", ""])! }, year: year)
    }
    let before = data(2026, [("2026-01-10", "Comunidad (1/4)", "60"), ("2026-04-10", "Comunidad (2/4)", "60"), ("2026-07-10", "Comunidad (3/4)", "60"), ("2026-12-10", "Comunidad (4/4)", "62"),
                             ("2026-02-01", "Tejado (3/4)", "45"), ("2026-03-01", "Tejado (4/4)", "45"), ("2026-10-05", "IBI", "310"), ("2026-03-05", "Seguro", "90"), ("", "Sin fecha", "5")])
    func missing(_ now: RentaData, _ today: String) -> [String] { RentaMissing.find(previous: before, current: now, today: d(today)).map(\.concept) }
    // cada cosa cuando llega su día; la derrama terminada, nunca
    #expect(missing(data(2027, []), "2027-01-05") == [] && missing(data(2027, []), "2027-03-20") == ["Comunidad", "Seguro"])
    #expect(missing(data(2027, [("2027-03-02", "seguro", "95")]), "2027-11-01") == ["Comunidad", "IBI"])
    let m = try #require(RentaMissing.find(previous: before, current: data(2027, []), today: d("2027-01-10")).first)
    #expect(m.phrase == "Comunidad 62,00 € cada trimestre" && m.day == d("2027-01-10"))
    let again = try #require(RentaDraft.parse(m.phrase, today: m.day))
    #expect(again.concept == "Comunidad" && again.payments.count == 4 && again.payments.last?.date == d("2027-10-10") && again.payments.allSatisfy { $0.amount == 62 })
}

@MainActor @Test func installmentsAppearInTheAgenda() throws {
    let store = Store(root: try syntheticVault())
    store.addRenta(try #require(RentaDraft.parse("derrama tejado 100 en 2 cuotas", today: d("2031-03-10"))))
    store.addRenta(try #require(RentaDraft.parse("ibi 300", today: d("2031-03-11"))))
    func payments() -> [AgendaItem] { store.agenda(from: d("2031-03-01"), to: d("2031-04-30")).values.flatMap { $0 }.filter { $0.kind == .payment }.sorted { $0.date < $1.date } }
    #expect(payments().map(\.date) == [d("2031-03-10"), d("2031-04-10")])   // el gasto suelto, no
    #expect(payments().first?.title.hasPrefix("Derrama tejado (1/2) · 50,00") == true)
    store.undo(); store.undo()
    #expect(payments().isEmpty)
    store.addRenta(try #require(RentaDraft.parse("derrama tejado 100 en 2 cuotas", today: d("2031-03-10"))))
    store.hiddenModules.insert(.renta)
    #expect(payments().isEmpty)
}

// MARK: Pesarse y medirse

@MainActor @Test func bodyTasksAskForTheNumber() throws {
    let root = try syntheticVault()
    let today = DayKey.string(DayKey.today())
    try "- [ ] Pesarse en ayunas y apuntarlo en [[Peso]] 📅 \(today) 🔁 every 2 weeks\n- [ ] Revisar [[Peso]] 📅 \(today)\n- [ ] Medir cintura y apuntarla en [[Medidas]] 📅 \(today)\n".write(to: root.appendingPathComponent("Notas/Cuerpo.md"), atomically: true, encoding: .utf8)
    let store = Store(root: root)
    store.writeNote(Measures.file, text: Measures.template)
    func task(_ s: String) throws -> TaskItem { try #require(store.tasks.first { $0.text.hasPrefix(s) && !$0.done }) }
    #expect(store.datum(askedBy: try task("Revisar")) == nil)
    store.setTask(try task("Medir"), done: true)
    #expect(store.askedDatum == .measure("Cintura"))
    store.setTask(try task("Pesarse"), done: true)
    #expect(store.askedDatum == .weight)
    store.undo()
    // apuntar el peso marca la tarea de hoy, deja la siguiente y se deshace de una vez
    let steps = store.undoStack.count
    store.addWeight(date: DayKey.today(), kg: 99.7, note: "")
    let weigh = store.tasks.filter { $0.text.hasPrefix("Pesarse") }
    #expect(weigh.contains { $0.done } && weigh.contains { !$0.done && $0.due! > DayKey.today() } && store.undoStack.count == steps + 1)
    #expect(store.tasks.contains { $0.text.hasPrefix("Revisar") && !$0.done })
    #expect(store.missingDatum(for: weigh[0]) == nil)   // con el peso de hoy ya no se pide
    store.undo()
    #expect(store.weight.last?.kg != 99.7 && store.tasks.contains { $0.text.hasPrefix("Pesarse") && !$0.done && $0.due == DayKey.today() })
    // un peso de otro día no toca las tareas
    store.addWeight(date: DayKey.adding(days: -5, to: DayKey.today()), kg: 101, note: "")
    #expect(store.tasks.contains { $0.text.hasPrefix("Pesarse") && !$0.done && $0.due == DayKey.today() })
}
