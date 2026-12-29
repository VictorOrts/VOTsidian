import Foundation
import Testing
@testable import VOTsidian

// Revisión completa del 29 de diciembre de 2026: subtareas que cambiaban de madre, copias en conflicto de la semana, casillas de
// tareas que se repiten, rutas cambiadas en Ajustes y fechas mal entendidas.

private func d(_ s: String) -> Date { DayKey.date(s)! }

// MARK: - Notas

@Test func newLinesGoAfterTheSubtasksOfTheLastItem() throws {
    let inbox = "# Inbox\n\n## Pendiente de clasificar\n- [ ] Mudanza\n  - [ ] Cajas\n    con cinta\n\n## Ideas\n- Viaje\n  detalle del viaje\n"
    let a = try #require(Edit.addInboxTask(inbox, task: "Llamar", due: nil))
    #expect(a.contains("- [ ] Mudanza\n  - [ ] Cajas\n    con cinta\n- [ ] Llamar\n"))
    #expect(Parse.tasks(a, file: "x").first { $0.text == "Cajas" }?.parent == 3)
    let b = try #require(Edit.appendToSection(inbox, section: "Ideas", line: "- Otra"))
    #expect(b.contains("- Viaje\n  detalle del viaje\n- Otra\n"))
    let c = try #require(Edit.addNoteTask("- [ ] Pintar\n  - [ ] Lijar\n    con lija fina\n", line: "- [ ] Barnizar"))
    #expect(c == "- [ ] Pintar\n  - [ ] Lijar\n    con lija fina\n- [ ] Barnizar\n")
}

@MainActor @Test func theWeekIsReadFromItsNoteAndNotFromAConflictCopy() throws {
    let root = try syntheticVault()
    let key = DayKey.weekKey(Date())
    let empty = weekFixture.replacingOccurrences(of: "✅", with: " ")
    for name in ["Revisión semanal \(key) 2", "Revisión semanal \(key) (copia en conflicto)", "Revisión semanal \(key) 3", "A \(key)"] {
        try empty.write(to: root.appendingPathComponent("\(VaultPath.revisiones)/\(name).md"), atomically: true, encoding: .utf8)
    }
    // El orden de un diccionario cambia entre uno y otro: con varios, alguno habría cogido la copia.
    for _ in 0..<8 {
        let store = Store(root: root)
        #expect(store.reviews[key]?.totalDone == 1)
        store.toggleHabit(key: key, habit: "Pasos", day: 0)
        #expect(store.reviews[key]?.totalDone == 2)
        store.undo()
    }
}

@MainActor @Test func tickingARepeatingTaskWhileReadingWritesTheNextOne() throws {
    let root = try syntheticVault()
    try "# Riego\n- [ ] Regar 📅 2026-12-01 🔁 every week\n- [ ] Mudanza\n  - [ ] Cajas\n".write(to: root.appendingPathComponent("Notas/Riego.md"), atomically: true, encoding: .utf8)
    let store = Store(root: root)
    let rel = "Notas/Riego.md"
    func lines() -> [String] { MD.lines(store.read(rel)) }
    store.toggleLine(rel, line: 1, raw: lines()[1])
    #expect(store.tasks(in: rel).filter { $0.text == "Regar" }.map(\.done) == [true, false])
    let i = try #require(lines().firstIndex { $0.contains("Mudanza") })
    store.toggleLine(rel, line: i, raw: lines()[i])
    #expect(store.tasks(in: rel).first { $0.text == "Cajas" }?.done == true)
    // Y se puede volver a abrir
    store.toggleLine(rel, line: i, raw: lines()[i])
    #expect(store.tasks(in: rel).first { $0.text == "Mudanza" }?.done == false)
}

@MainActor @Test func leftoversOfInterruptedBackupsAreRemoved() throws {
    let root = try syntheticVault()
    let backups = root.deletingLastPathComponent().appendingPathComponent("copias")
    let fm = FileManager.default
    for name in [".V-auto-2026-12-01.partial", ".V-auto-2026-12-02.staging", "V-auto-2026-12-03"] {
        try fm.createDirectory(at: backups.appendingPathComponent(name), withIntermediateDirectories: true)
    }
    try "x".write(to: backups.appendingPathComponent(".V-auto-2026-12-04.partial.dmg"), atomically: true, encoding: .utf8)
    try "x".write(to: backups.appendingPathComponent("V.partial"), atomically: true, encoding: .utf8)
    Store(root: root, backups: backups).removeStaleStaging()
    #expect(try fm.contentsOfDirectory(atPath: backups.path).sorted() == ["V-auto-2026-12-03", "V.partial"])
}

// MARK: - Fechas

@Test func morningIsNotTomorrow() {
    let today = d("2026-12-29")   // martes
    #expect(NaturalDate.extract("correr por la mañana", today: today).date == nil)
    #expect(NaturalDate.extract("correr esta mañana", today: today).date == nil)
    #expect(NaturalDate.extract("pastilla cada mañana", today: today).date == nil)
    #expect(NaturalDate.extract("dentista el viernes por la mañana", today: today).date == d("2027-01-01"))
    let r = NaturalDate.extract("llamar mañana por la mañana", today: today)
    #expect(r.date == d("2026-12-30") && r.text == "llamar por la mañana")
    #expect(NaturalDate.extract("comprar pan mañana", today: today).date == d("2026-12-30"))
}

@Test func aYearHasTwoOrFourDigits() {
    let today = d("2026-12-29")
    #expect(NaturalDate.extract("pagar 25/11/202", today: today).date == nil)
    #expect(NaturalDate.extract("pagar 25/11/27", today: today).date == d("2027-11-25"))
    #expect(NaturalDate.extract("pagar 25/11/2027", today: today).date == d("2027-11-25"))
    #expect(NaturalDate.extract("pagar 25/11", today: today).date == d("2027-11-25"))
}

// MARK: - Módulos

@MainActor @Test func closedHouseItemsDoNotRemind() throws {
    let root = try syntheticVault()
    let day = DayKey.adding(days: 5, to: DayKey.today()), date = DayKey.string(day)
    let casa = "# Casa\n## Reformas\n| Qué | Cuándo | Estado |\n| :-- | :-- | :-- |\n| Baño | \(date) | Hecho |\n| Techo | \(date) | Idea |\n"
        + "\n## Compras\n| Qué | Cuándo | Estado |\n| :-- | :-- | :-- |\n| Sofá | \(date) | Comprado |\n| Mesa | \(date) | |\n"
    try casa.write(to: root.appendingPathComponent(VaultPath.casa), atomically: true, encoding: .utf8)
    let store = Store(root: root)
    #expect(store.agenda(from: day, to: day)[date]?.filter { $0.screen == .casa }.map(\.title) == ["Techo", "Mesa"])
    #expect(store.reminderSources().events.map(\.0).filter { ["Baño", "Techo", "Sofá", "Mesa"].contains($0) } == ["Techo", "Mesa"])
}

@Test func aCommaInsideANumberDoesNotSplitTheShopping() {
    #expect(QuickCommand.parse("compra leche 1,5 l, pan y huevos") == .shopping(["leche 1,5 l", "pan", "huevos"]))
}

@Test func shoppingPhrasesSplitOnlyWhereTheyShould() {
    #expect(Shopping.pieces("2,5 kg de patatas,pan") == ["2,5 kg de patatas", "pan"])
    #expect(Shopping.pieces("huevos 12, 2 yogures , ,sal y aceite") == ["huevos 12", "2 yogures", "sal", "aceite"])
    #expect(Shopping.pieces(" , ").isEmpty)
}

@Test func petAgeUsesTheRightWords() {
    let pet = MascotaData(birth: d("2024-11-15"))
    #expect(pet.age(on: d("2026-12-29")) == "2 años y 1 mes")
    #expect(pet.age(on: d("2025-11-20")) == "1 año")
    #expect(pet.age(on: d("2025-04-20")) == "5 meses")
    #expect(pet.age(on: d("2024-11-20")) == "0 meses")
    #expect(pet.age(on: d("2024-01-01")) == nil && MascotaData().ageText == nil)
}

@Test func reachingTheGoalIsNotZeroKilosLeft() {
    func weight(_ kg: Double, goal: Double = 80) -> WeightData {
        WeightData(initialKg: 90, goalKg: goal, records: [WeightRecord(date: d("2026-12-01"), kg: kg, note: "", line: 1)])
    }
    #expect(weight(84.5).remainingText == "faltan 4,5 kg")
    #expect(weight(79).remainingText == "objetivo conseguido")
    #expect(weight(84, goal: 0).remainingText == nil && WeightData().remainingText == nil)
}

@Test func aWeekWithoutNoteBreaksTheStreak() {
    func week(_ key: String, days: Int) -> (String, WeekReview) {
        (key, WeekReview(key: key, exists: true, habits: [HabitWeek(name: "Agua", days: (0..<7).map { $0 < days })]))
    }
    let today = d("2026-12-29")   // martes de la semana 53
    let all = Dictionary(uniqueKeysWithValues: [week("2026-W48", days: 7), week("2026-W50", days: 7), week("2026-W51", days: 6), week("2026-W52", days: 7), week("2026-W53", days: 1)])
    #expect(WeekReview.streak(all, upTo: "2026-W53", today: today) == 3)   // la 49 no tiene nota; la 53 está en curso
    #expect(WeekReview.streak(all, upTo: "2026-W51", today: today) == 2)
    #expect(WeekReview.streak(all, upTo: "2026-W49", today: today) == 0)
    #expect(WeekReview.streak([:], upTo: "2026-W53", today: today) == 0)
    // Por el cambio de año, con la semana 53 en medio
    let next = all.merging([week("2026-W53", days: 7), week("2027-W01", days: 2)]) { $1 }
    #expect(WeekReview.streak(next, upTo: "2027-W01", today: d("2027-01-05")) == 4)
}

@Test func theCalendarOnlyOffersWhatCanBeAdded() {
    typealias Kind = CalendarioView.Kind
    #expect(Kind.available(weight: true, medication: true, future: false) == Kind.allCases)
    #expect(Kind.available(weight: true, medication: true, future: true) == [.tarea, .cita, .nota])
    #expect(Kind.available(weight: true, medication: false, future: false) == [.tarea, .cita, .nota, .peso])
}

/// En `@MainActor` y sin esperas: la ruta es global y ningún otro test del `Store` corre entre medias.
@MainActor @Test func goingBackToAnEarlierPathReadsItsNoteAgain() throws {
    let root = try syntheticVault()
    func note(_ name: String) -> String { "# Objetivo\n\n## Hitos\n\n| Hito | Kg | Estado |\n| :-- | :-- | :-- |\n| \(name) | 90 | |\n" }
    try FileManager.default.createDirectory(at: root.appendingPathComponent(VaultPath.folder("proyecto")), withIntermediateDirectories: true)
    try note("Uno").write(to: root.appendingPathComponent(VaultPath.proyecto), atomically: true, encoding: .utf8)
    try note("Dos").write(to: root.appendingPathComponent("Notas/Otro.md"), atomically: true, encoding: .utf8)
    let store = Store(root: root)
    #expect(store.milestones.map(\.name) == ["Uno"])
    defer { VaultPath.setOverride("proyecto", nil) }
    VaultPath.setOverride("proyecto", "Notas/Otro.md")
    store.reload()
    #expect(store.milestones.map(\.name) == ["Dos"])
    VaultPath.setOverride("proyecto", nil)
    store.reload()
    #expect(store.milestones.map(\.name) == ["Uno"])
}
