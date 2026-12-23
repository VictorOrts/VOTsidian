import Foundation
import SwiftUI
import Testing
@testable import VOTsidian

// MARK: - Fechas naturales, agenda y enlaces

@Test func naturalDates() {
    let today = DayKey.date("2026-10-19")! // lunes
    func t(_ s: String) -> (String, String?) { let r = NaturalDate.extract(s, today: today); return (r.text, r.date.map(DayKey.string)) }
    #expect(t("llamar al dentista el viernes") == ("llamar al dentista", "2026-10-23"))
    #expect(t("pagar 25/11") == ("pagar", "2026-11-25"))
    #expect(t("revisar en 3 días") == ("revisar", "2026-10-22"))
    #expect(t("mañana comprar pan") == ("comprar pan", "2026-10-20"))
    #expect(t("reunión el lunes") == ("reunión", "2026-10-26"))
    #expect(t("cita 3 de noviembre") == ("cita", "2026-11-03"))
    #expect(t("pasado mañana llamar") == ("llamar", "2026-10-21"))
    #expect(t("entregar el 25") == ("entregar", "2026-10-25"))
    #expect(t("renovar 2027-01-05 pasaporte") == ("renovar pasaporte", "2027-01-05"))
    #expect(t("hoy revisar correo") == ("revisar correo", "2026-10-19"))
    #expect(t("5/1") == ("", "2027-01-05"))
    #expect(t("tomar 5 g de magnesio") == ("tomar 5 g de magnesio", nil))
    #expect(t("sin fecha aquí") == ("sin fecha aquí", nil))
    // el día de la semana delante de la fecha, «que viene», «dentro de», palabras, meses sueltos y conectores dobles
    #expect(t("el lunes 2 de noviembre cita") == ("cita", "2026-11-02"))
    #expect(t("examen el viernes 30/10") == ("examen", "2026-10-30"))
    #expect(t("fiesta el viernes que viene") == ("fiesta", "2026-10-23"))
    #expect(t("dentro de 3 días ir al banco") == ("ir al banco", "2026-10-22"))
    #expect(t("revisar en una semana") == ("revisar", "2026-10-26"))
    #expect(t("renovar DNI en enero") == ("renovar DNI", "2027-01-01"))
    #expect(t("hacer la declaración en octubre") == ("hacer la declaración", "2026-10-19"))
    #expect(t("regalo para el 15 de noviembre") == ("regalo", "2026-11-15"))
    // un 29 de febrero sin año es el del próximo año bisiesto, no «el 29» de este mes
    #expect(t("llamar el 29 de febrero") == ("llamar", "2028-02-29"))
}

@Test func naturalTasksWithRangesAndShopping() {
    let today = DayKey.date("2026-10-19")!
    let r = NaturalDate.extractTask("reunión 9:00-10:30", today: today)
    #expect(r.text == "reunión" && r.time == 9 * 60 && r.duration == 90)
    #expect(NaturalDate.extractTask("subir de 3-5 kg", today: today).duration == nil)
    #expect(NaturalDate.extractTask("leer al día", today: today).recurrence == "day")
    // «comprar» con fecha es una tarea; sin fecha, la lista de la compra
    #expect(QuickCommand.parse("comprar regalo el 15 de noviembre", today: today) == nil)
    #expect(QuickCommand.parse("comprar leche y pan", today: today) == .shopping(["leche", "pan"]))
    #expect(QuickCommand.parse("compra leche mañana", today: today) == .shopping(["leche mañana"]))
}

@MainActor @Test func agendaDiaryAndLinkRepairOnCopy() throws {
    guard let path = ProcessInfo.processInfo.environment["VAULT_COPY"] else { return }
    let store = Store(root: try tempVaultCopy(path))
    let today = DayKey.today()
    let range = store.agenda(from: today, to: DayKey.adding(days: 400, to: today))
    let kinds = Set(range.values.flatMap { $0 }.map(\.kind.rawValue))
    print("AGENDA kinds", kinds.sorted(), "días con algo", range.count)
    #expect(kinds.contains("doseNext") && kinds.contains("birthday"))

    // nota del día
    let day = DayKey.date("2026-11-05")!
    store.appendToDiary(day, text: "Primera")
    store.appendToDiary(day, text: "Segunda")
    let diary = store.read(Store.diaryPath(day))
    #expect(diary.hasPrefix("---\ntipo: diario\nfecha: 2026-11-05\n---") && DiaryParts(diary, day: day).body.hasSuffix("Segunda"))
    #expect(store.notes.contains { $0.path == "Diario/2026-11-05.md" })
    #expect(store.agenda(from: day, to: day)[DayKey.string(day)]?.contains { $0.kind == .diary } == true)

    // tarea con fecha desde el calendario + aplazar
    store.addTask("Probar calendario", due: day)
    let task = try #require(store.tasks.first { $0.text == "Probar calendario" })
    #expect(task.due == day)
    store.reschedule(task, to: DayKey.date("2026-11-06")!)
    #expect(store.tasks.first { $0.text == "Probar calendario" }?.due == DayKey.date("2026-11-06"))

    // enlaces: [[Medicos]] se repara a Médico; las pantallas no cuentan como rotas
    store.edit("Revisiones/Revisión semanal 2026-W43.md") { $0 + "\nver [[Medicos]] y [[Tareas]] y [[Inexistente]]\n" }
    let broken = store.brokenLinks()
    #expect(broken.contains { $0.target == "Medicos" && $0.suggestion == "Médico" })
    #expect(!broken.contains { $0.target == "Tareas" })
    #expect(broken.contains { $0.target == "Inexistente" && $0.suggestion == nil })
    #expect(store.repairLinks() == 1)
    #expect(store.read("Revisiones/Revisión semanal 2026-W43.md").contains("[[Médico]]"))
    #expect(store.fuzzyResolve("Medicos") == VaultPath.medico)
}

@Test func recurringTasks() throws {
    let today = DayKey.date("2026-10-19")!
    #expect(DayKey.string(Recurrence.next(after: DayKey.date("2026-10-01"), rule: "month", today: today)!) == "2026-11-01")
    #expect(DayKey.string(Recurrence.next(after: DayKey.date("2026-10-05"), rule: "week", today: today)!) == "2026-10-19")
    #expect(DayKey.string(Recurrence.next(after: nil, rule: "3 days", today: today)!) == "2026-10-22")
    #expect(Recurrence.describe("2 weeks") == "cada 2 semanas" && Recurrence.describe("month") == "cada mes")

    let text = "# T\n- [ ] Pagar alquiler 📅 2026-11-01 🔁 every month\n- [ ] Otra"
    let task = Parse.tasks(text, file: "a.md")[0]
    #expect(task.recurrence == "month" && task.text == "Pagar alquiler" && DayKey.string(task.due!) == "2026-11-01")
    let done = try #require(Edit.completeRecurring(text, task: task, today: today))
    #expect(done.contains("- [x] Pagar alquiler 📅 2026-11-01 🔁 every month [completion:: 2026-10-19]"))
    #expect(done.contains("\n- [ ] Pagar alquiler 📅 2026-12-01 🔁 every month\n- [ ] Otra"))
    let all = Parse.tasks(done, file: "a.md")
    #expect(all.filter { !$0.done && $0.text == "Pagar alquiler" }.count == 1)
    // editar conserva la repetición
    let edited = try #require(Edit.updateTask(text, task: task, newText: "Pagar alquiler piso", due: DayKey.date("2026-11-02")))
    #expect(edited.contains("- [ ] Pagar alquiler piso 📅 2026-11-02 🔁 every month"))
    // inbox
    let inbox = try #require(Edit.addInboxTask("## Pendiente de clasificar\n- [ ] x", task: "Regar", due: DayKey.date("2026-10-22"), recurrence: "3 days"))
    #expect(inbox.contains("- [ ] Regar 📅 2026-10-22 🔁 every 3 days"))
}

@Test func naturalRecurrence() {
    let today = DayKey.date("2026-10-19")!
    func p(_ s: String) -> (String, String?, String?) { let r = NaturalDate.extractTask(s, today: today); return (r.text, r.recurrence, r.date.map(DayKey.string)) }
    #expect(p("pagar el alquiler cada mes") == ("pagar el alquiler", "month", "2026-11-19"))
    #expect(p("regar las plantas cada 3 días") == ("regar las plantas", "3 days", "2026-10-22"))
    #expect(p("gimnasio cada lunes") == ("gimnasio", "week", "2026-10-26"))
    #expect(p("revisión todos los meses el 5") == ("revisión", "month", "2026-11-05"))
    #expect(p("llamar mañana") == ("llamar", nil, "2026-10-20"))
}

/// «esta semana», «la semana que viene», «el finde», «a fin de mes» y la hora desde ahora («en 10 minutos», «dentro de 2 horas»).
@Test func naturalWeeksMonthEndAndRelativeTimes() throws {
    let monday = try #require(DayKey.date("2026-10-26"))   // lunes
    func t(_ s: String, _ today: Date = monday) -> (String, String?) { let r = NaturalDate.extract(s, today: today); return (r.text, r.date.map(DayKey.string)) }
    #expect(t("revisar seguros esta semana") == ("revisar seguros", "2026-11-01"))
    #expect(t("llamar al banco la semana que viene") == ("llamar al banco", "2026-11-02"))
    #expect(t("pintar la valla la próxima semana") == ("pintar la valla", "2026-11-02"))
    #expect(t("limpiar el coche este finde") == ("limpiar el coche", "2026-10-31"))
    #expect(t("limpiar el coche el fin de semana", try #require(DayKey.date("2026-11-01"))) == ("limpiar el coche", "2026-11-01"))   // domingo: hoy
    #expect(t("pagar el alquiler a fin de mes") == ("pagar el alquiler", "2026-10-31"))
    #expect(t("revisar a final de mes", try #require(DayKey.date("2026-02-10"))) == ("revisar", "2026-02-28"))
    // Lo de antes sigue igual: un día de la semana, y «cada semana» es una repetición, no una fecha.
    #expect(t("dentista el viernes") == ("dentista", "2026-10-30"))
    #expect(NaturalDate.extractTask("regar cada semana", today: monday).recurrence == "week")

    let now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 26, hour: 22, minute: 47)))
    let a = NaturalDate.extractTask("sacar la ropa en 10 minutos", today: monday, now: now)
    #expect(a.text == "sacar la ropa" && a.date.map(DayKey.string) == "2026-10-26" && a.time == 22 * 60 + 57)
    let b = NaturalDate.extractTask("llamar a Ana dentro de 2 horas", today: monday, now: now)
    #expect(b.text == "llamar a Ana" && b.date.map(DayKey.string) == "2026-10-27" && b.time == 47)   // pasa de medianoche: mañana
    #expect(NaturalDate.extractTask("apagar el horno en media hora", today: monday, now: now).time == 23 * 60 + 17)
    #expect(NaturalDate.extractTask("salir en hora y media", today: monday, now: now).time == 17)   // 22:47 + 1 h 30 = 00:17
    // «en 3 días» sigue siendo una fecha, y «durante 10 minutos», una duración.
    #expect(NaturalDate.extractTask("revisar en 3 días", today: monday, now: now).time == nil)
    #expect(NaturalDate.extractTask("meditar durante 10 minutos", today: monday, now: now).duration == 10)
    let c = NaturalDate.extractDateTime("cita en 2 horas", today: monday, now: now)
    #expect(c.text == "cita" && c.time == 47 && c.date.map(DayKey.string) == "2026-10-27")
}

@MainActor @Test func diaryLineIgnoresWhatTheAppWrites() {
    let day = DayKey.date("2026-12-23")!
    let template = Store.diaryTemplate(day), related = "\n---\nRelacionado: [[Revisión semanal 2026-W52]]\n"
    #expect(Parse.diaryLine("") == nil && Parse.diaryLine(template) == nil && Parse.diaryLine(template + "- ") == nil)
    #expect(Parse.diaryLine(template + related) == nil)
    #expect(Parse.diaryLine(template + "Llamar al banco\n\nDerramas\n" + related) == "Llamar al banco")
    #expect(Parse.diaryLine(template + "- 10:30 Primera\n") == "10:30 Primera")
    #expect(Parse.diaryLine(template + "- [ ] Llamar\n") == "Llamar" && Parse.diaryLine(template + "## Compras\n") == "Compras")
    #expect(Parse.diaryLine("---\r\ntipo: diario\r\n---\r\n\r\nHola\r\n") == "Hola")
    #expect(Parse.diaryLine("---\nsin cerrar\n") == "sin cerrar")
}

@MainActor @Test func calendarMarksOnlyDaysWithSomethingWritten() throws {
    let store = Store(root: try syntheticVault())
    let day = DayKey.date("2026-12-23")!, sleepOnly = DayKey.date("2026-12-22")!
    func line(_ d: Date) -> String? { store.diaryLine(in: store.agenda(from: d, to: d)[DayKey.string(d)] ?? []) }
    #expect(line(day) == nil)
    store.setDiaryValue(sleepOnly, "sueno_h", 7)
    store.setDiaryValue(day, "sueno_h", 7)
    #expect(line(sleepOnly) == nil && line(day) == nil)
    store.edit(Store.diaryPath(day)) { $0.replacingOccurrences(of: "\n---\nRelacionado", with: "\nLlamar al banco\n\n---\nRelacionado") }
    #expect(line(day) == "Llamar al banco" && line(sleepOnly) == nil)
}

@Test func diaryPartsKeepEveryCharacter() {
    let day = DayKey.date("2026-12-23")!
    let title = "# " + Store.diaryTitle(day), front = "---\ntipo: diario\nsueno_h: 7\n---\n", related = "---\nRelacionado: [[Inbox]]\n"
    let texts = ["", "\n", "Hola", "Hola\n\n", front, "---\ntipo: diario\n---", front + "\n" + title + "\n\n", front + "\n" + title + "\n\n" + related,
                 front + "\n" + title + "\n\nHola\n\nAdiós\n\n" + related, front + "\n# Otro título\n\nHola\n" + related, related,
                 "---\nsin cerrar\n", front + "a\n---\nb\n\n---\n\nRelacionado: [[A]]", (front + "\nHola\n\n" + related).replacingOccurrences(of: "\n", with: "\r\n")]
    for t in texts {
        let p = DiaryParts(t, day: day)
        #expect(p.head + p.body + p.tail == t, "se perdió algo de \(t.debugDescription)")
        // Escribir y releer da lo escrito, sin tocar lo de la app.
        var q = p; q.body = "Nuevo\n\nmás"
        let again = DiaryParts(q.text, day: day)
        #expect(again.body == q.body && q.text.hasPrefix(p.head) && q.text.hasSuffix(p.tail), "\(t.debugDescription) → \(q.text.debugDescription)")
    }
    func body(_ t: String) -> String { DiaryParts(t, day: day).body }
    #expect(body(front + "\n" + title + "\n\nHola\n\nAdiós\n\n" + related) == "Hola\n\nAdiós")
    #expect(body(front + "\n" + title + "\n\n" + related) == "" && body(front + "\n# Otro título\n\nHola\n") == "# Otro título\n\nHola")
    #expect(body("Hola\nRelacionado: con lo de ayer\n") == "Hola\nRelacionado: con lo de ayer")
    var empty = DiaryParts(front + "\n" + title + "\n\n" + related, day: day); empty.body = "Hola"
    #expect(empty.text == front + "\n" + title + "\n\nHola\n\n" + related)
}

@MainActor @Test func diaryEntriesGoBeforeRelated() throws {
    let store = Store(root: try syntheticVault())
    let day = DayKey.date("2026-12-23")!
    store.appendToDiary(day, text: "Primera"); store.appendToDiary(day, text: "Segunda")
    let parts = DiaryParts(store.read(Store.diaryPath(day)), day: day)
    #expect(parts.body.split(separator: "\n").count == 2 && parts.body.hasSuffix("Segunda") && parts.tail.contains("Relacionado:"))
}

@Test func plainTitlesDropLinkBrackets() {
    #expect(MDParser.plain("Pesarse en ayunas y apuntarlo en [[Peso]]") == "Pesarse en ayunas y apuntarlo en Peso")
    #expect(MDParser.plain("ver [[Casa#Obras|la obra]] **ya**") == "ver la obra ya" && MDParser.plain("sin marcas") == "sin marcas")
}

// MARK: - Diario a tareas y huecos de hábitos

@Test func diaryLinesBecomeTasks() throws {
    let day = DayKey.date("2026-12-21")!, today = DayKey.date("2026-12-23")!   // lunes y miércoles
    let body = "# Título\n\nLlamar al banco mañana a las 10:00\n- 10:30 comprar bombillas\n  - regar\n- [ ] ya es tarea\n- [x] hecha\n| a | b |\n> cita\n```\ncódigo\n```\n---\n25\nel viernes 1 de enero revisar"
    let lines = DiaryTasks.candidates(body)
    #expect(lines.map(\.text) == ["Llamar al banco mañana a las 10:00", "comprar bombillas", "regar", "el viernes 1 de enero revisar"])
    func line(_ i: Int) throws -> (String, Date) {
        let out = try #require(DiaryTasks.convert(body, lines[i], day: day, today: today))
        #expect(MD.lines(out.body).count == MD.lines(body).count)
        return (MD.lines(out.body)[lines[i].index], out.due)
    }
    // «mañana», desde el día de la nota; sin fecha, hoy si el día ya pasó
    #expect(try line(0).0 == "- [ ] Llamar al banco 📅 2026-12-22 ⏰ 10:00")
    #expect(try line(1).0 == "- [ ] comprar bombillas 📅 2026-12-23")
    #expect(try line(2).0 == "  - [ ] regar 📅 2026-12-23")
    #expect(try line(3).0 == "- [ ] revisar 📅 2027-01-01")
    let ahead = try #require(DiaryTasks.convert("regar", DiaryTasks.Line(index: 0, text: "regar"), day: today, today: day))
    #expect(ahead.due == today)
    #expect(DiaryTasks.convert("otra cosa", DiaryTasks.Line(index: 0, text: "regar"), day: day, today: today) == nil)
}

@Test func habitGapsAreTheEmptyDaysOfTheLastWeek() {
    func week(_ key: String, _ marks: [Int]) -> WeekReview {
        WeekReview(key: key, exists: true, habits: [HabitWeek(name: "Agua", days: (0..<7).map(marks.contains)), HabitWeek(name: "Pasos", days: Array(repeating: false, count: 7))])
    }
    func gaps(_ r: [WeekReview], _ today: String) -> [String] { WeekReview.gaps(Dictionary(uniqueKeysWithValues: r.map { ($0.key, $0) }), today: DayKey.date(today)!).map(DayKey.string) }
    // domingo en blanco, visto el miércoles; el lunes y el martes, marcados
    #expect(gaps([week("2026-W51", [0, 1, 2, 3, 4, 5]), week("2026-W52", [0, 1])], "2026-12-23") == ["2026-12-20"])
    #expect(gaps([week("2026-W51", [0, 1, 2, 3, 4, 5]), week("2026-W52", [0, 1])], "2026-12-28") == ["2026-12-23", "2026-12-24", "2026-12-25", "2026-12-26", "2026-12-27"])
    // recién empezado: los días de antes de la primera marca no son huecos, ni una semana sin nota
    #expect(gaps([week("2026-W52", [2])], "2026-12-25") == ["2026-12-24"] && gaps([week("2026-W52", [])], "2026-12-25") == [] && gaps([], "2026-12-25") == [])
}

/// La nota de la semana solo trae los hábitos: los textos de las revisiones se quitaron porque quedaban siempre vacíos.
@Test func weekTemplateHasOnlyHabits() {
    let text = Template.week(key: "2026-W53", monday: DayKey.date("2026-12-28")!, habits: [HabitDef(name: "Agua")])
    #expect(MD.lines(text).filter { $0.hasPrefix("## ") } == ["## Hábitos de la semana"] && !text.contains("- [ ]") && !text.contains("**"))
}
