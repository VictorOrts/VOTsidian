import Foundation
import Testing
@testable import VOTsidian

// El registro diario: marcar todos los hábitos, la nota de la semana que se crea sola y el peso en un campo.

@Test func allHabitsOfADayAreMarkedAtOnce() throws {
    let all = try #require(Edit.setAllHabits(weekFixture, day: 0, done: true))
    let week = Parse.week(all, key: "k")
    #expect(week.habits.allSatisfy { $0.days[0] } && week.habits.allSatisfy { $0.count == 1 })
    #expect(Edit.setAllHabits(all, day: 0, done: true) == nil)            // ya estaban: no se escribe nada
    let none = try #require(Edit.setAllHabits(all, day: 0, done: false))
    #expect(Parse.week(none, key: "k").habits.allSatisfy { $0.count == 0 })
    #expect(Edit.setAllHabits(weekFixture, day: 7, done: true) == nil && Edit.setAllHabits(weekFixture, day: -1, done: true) == nil)
    #expect(Edit.setAllHabits("# Sin tabla\n", day: 0, done: true) == nil && Edit.setAllHabits("| Hábito | L |", day: 0, done: true) == nil)
    // las notas de antes, con sus textos, los conservan tal cual
    for kept in ["- **Logros:** Todo bien", "1. Uno", "- Dentista el martes"] { #expect(all.contains(kept)) }
}

@Test func weekDaysStartOnMonday() throws {
    let monday = try #require(DayKey.date("2026-12-21"))
    #expect((0..<7).map { WeekReview.index(of: DayKey.adding(days: $0, to: monday)) } == Array(0..<7))
}

@MainActor @Test func markingAllHabitsIsOneUndo() throws {
    let store = Store(root: try syntheticVault())
    let today = DayKey.today(), key = DayKey.weekKey(today), i = WeekReview.index(of: today)
    let before = store.read(store.reviewFile(key))
    store.setAllHabits(on: today, done: true)
    #expect(store.reviews[key]?.habits.allSatisfy { $0.days[i] } == true)
    store.undo()
    #expect(store.read(store.reviewFile(key)) == before)
}

@MainActor @Test func thisWeeksNoteIsCreatedOnlyOnce() throws {
    let root = try syntheticVault()
    let store = Store(root: root)
    let key = DayKey.weekKey(DayKey.today())
    let kept = store.read(store.reviewFile(key))
    store.ensureThisWeek()                                               // ya hay nota: no se toca
    #expect(store.read(store.reviewFile(key)) == kept)
    // sin nota de esta semana, se crea con los hábitos de la anterior y sin marcar
    let last = DayKey.weekKey(DayKey.adding(days: -7, to: DayKey.today()))
    try FileManager.default.moveItem(at: store.url(store.reviewFile(key)), to: store.url(store.reviewFile(last)))
    store.reload()
    #expect(store.reviews[key] == nil)
    store.ensureThisWeek()
    #expect(store.reviews[key]?.habits.map(\.name) == ["Proteína", "Pasos"] && store.reviews[key]?.habits.allSatisfy { $0.count == 0 } == true)
    // una carpeta que aún no es válida no recibe notas
    let empty = Store(root: FileManager.default.temporaryDirectory.appendingPathComponent("nada-\(UUID().uuidString)"))
    empty.ensureThisWeek()
    #expect(empty.reviews.isEmpty && !FileManager.default.fileExists(atPath: empty.root.path))
}

@Test func quickWeightAcceptsWhatPeopleType() {
    #expect(QuickWeightField.kg("101,2") == 101.2 && QuickWeightField.kg(" 80.5 kg ") == 80.5 && QuickWeightField.kg("80") == 80)
    for bad in ["", "abc", "12", "1000", "-80", "nan"] { #expect(QuickWeightField.kg(bad) == nil, "\(bad)") }
}

@Test func theCurrentWeekOnlyCountsTheDaysSoFar() throws {
    let monday = try #require(DayKey.monday(ofWeek: "2026-W52"))
    #expect(DayKey.string(monday) == "2026-12-21" && DayKey.monday(ofWeek: "nada") == nil)
    #expect(DayKey.monday(ofWeek: "2026-W53").map(DayKey.string) == "2026-12-28")
    func week(_ marked: Int...) -> WeekReview {
        WeekReview(key: "2026-W52", exists: true, habits: ["A", "B"].map { HabitWeek(name: $0, days: (0..<7).map(marked.contains)) })
    }
    let tuesday = DayKey.adding(days: 1, to: monday)
    #expect(week(0, 1).rate(today: tuesday) == 1)                         // lunes y martes hechos: 100 %, no 28 %
    #expect(week(0).rate(today: tuesday) == 1)                            // hoy no resta hasta que se marca algo
    #expect(week().rate(today: monday) == nil)                            // lunes por la mañana: aún no hay nada que contar
    #expect(week().rate(today: tuesday) == 0)
    #expect(week(0, 1).progress(today: DayKey.adding(days: 20, to: monday)) == (4, 14))   // pasada: los siete días
    #expect(week(5).rate(today: tuesday) == 0)                            // un día futuro marcado no cuenta
}

@Test func correctingTheWeightKeepsItsNote() throws {
    let day = try #require(DayKey.date("2026-12-22"))
    let first = try #require(Edit.addWeight(pesoFixture, date: day, kg: 100.5, note: "Bien | mejorando"))
    let fixed = try #require(Edit.addWeight(first, date: day, kg: 100.2, note: ""))
    let r = try #require(Parse.weight(fixed).records.first { $0.date == day })
    #expect(r.kg == 100.2 && r.note == "Bien | mejorando")
    let other = try #require(Edit.addWeight(fixed, date: day, kg: 100, note: "Otra"))
    #expect(Parse.weight(other).records.first { $0.date == day }?.note == "Otra")
}

@MainActor @Test func brokenLinksToMonthsAreNotDiaryNotes() throws {
    let root = try syntheticVault()
    try FileManager.default.createDirectory(at: root.appendingPathComponent("Diario"), withIntermediateDirectories: true)
    try "# Día\n".write(to: root.appendingPathComponent("Diario/2025-10-21.md"), atomically: true, encoding: .utf8)
    try "[[2025-10]] · [[Nota borrada]]\n\nVer [[Nota borrada|la boda]].\n".write(to: root.appendingPathComponent("Rotos.md"), atomically: true, encoding: .utf8)
    let store = Store(root: root)
    #expect(store.fuzzyResolve("2025-10") == nil && store.fuzzyResolve("2025-10-21") == "Diario/2025-10-21.md")
    let broken = store.brokenLinks().filter { $0.path == "Rotos.md" }
    #expect(broken.map(\.target) == ["2025-10", "Nota borrada"] && broken.first?.candidates.isEmpty == true && broken.first?.suggestion == nil)
    let gone = try #require(broken.last)
    store.removeLink(gone)
    #expect(store.read("Rotos.md") == "[[2025-10]]\n\nVer la boda.\n")
    store.undo()
    #expect(store.read("Rotos.md").contains("[[Nota borrada]]"))
}
