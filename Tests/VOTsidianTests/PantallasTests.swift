import AppKit
import SwiftUI
import Testing
@testable import VOTsidian

// Subtareas, selección múltiple, índice de la nota, el año de hábitos y la comparación de meses.

private let nested = """
# Mudanza

- [ ] Preparar 📅 2026-12-28
  - [ ] Cajas
    - [x] Comprar cinta [completion:: 2026-12-20]
  - nota suelta
  - [ ] Avisar al casero 📅 2026-12-26

  - [ ] Llaves
- [ ] Otra
\t- [ ] Con tabulador
Texto
  - [ ] Huérfana
"""

@Test func subtasksHangFromTheTaskAbove() throws {
    let t = Parse.tasks(nested, file: "M.md")
    let by = Dictionary(uniqueKeysWithValues: t.map { ($0.text, $0) })
    let top = try #require(by["Preparar"]), boxes = try #require(by["Cajas"])
    #expect(top.parent == nil && top.subTotal == 4 && top.subDone == 1)
    #expect(boxes.parent == top.line && boxes.subTotal == 1 && by["Comprar cinta"]?.parent == boxes.line)
    #expect(by["Llaves"]?.parent == top.line)                              // una línea en blanco no corta
    #expect(by["Con tabulador"]?.parent == by["Otra"]?.line)
    #expect(by["Huérfana"]?.parent == nil && by["Huérfana"]?.nested == false)
    // dentro de su tarea, salvo que tenga su propia fecha
    #expect(boxes.nested && by["Avisar al casero"]?.nested == false && by["Preparar"]?.nested == false)
    // con la madre ya hecha, lo pendiente vuelve a salir suelto
    #expect(Parse.tasks("- [x] a\n  - [ ] b\n", file: "M.md").last?.nested == false)
    #expect(WeekPlan.build(tasks: t, agenda: [:], weekStart: DayKey.weekStart(Date())).undated.map(\.text) == ["Huérfana", "Otra"])
}

@Test func completingATaskCompletesItsSubtasks() throws {
    let day = try #require(DayKey.date("2026-12-23"))
    let t = Parse.tasks(nested, file: "M.md")
    let done = try #require(Edit.setTask(nested, task: t[0], done: true, on: day))
    let after = Parse.tasks(done, file: "M.md")
    #expect(after.prefix(5).allSatisfy(\.done) && after.dropFirst(5).allSatisfy { !$0.done })
    #expect(after[2].completed == DayKey.date("2026-12-20"))               // la que ya estaba conserva su día
    let reopened = try #require(Edit.setTask(done, task: after[0], done: false))
    #expect(Parse.tasks(reopened, file: "M.md").filter(\.done).count == 4)
}

@Test func deletingAndAddingSubtasksKeepsTheRest() throws {
    let t = Parse.tasks(nested, file: "M.md")
    #expect(Edit.deleteTask(nested, task: t[0]) == "# Mudanza\n\n  - nota suelta\n\n- [ ] Otra\n\t- [ ] Con tabulador\nTexto\n  - [ ] Huérfana")
    let added = try #require(Edit.addSubtask(nested, to: t[0], line: "- [ ] Gas"))
    #expect(added.contains("  - [ ] Llaves\n  - [ ] Gas\n- [ ] Otra"))
    #expect(Edit.addSubtask("1. [ ] Uno\n2. [ ] Dos", to: Parse.tasks("1. [ ] Uno\n2. [ ] Dos", file: "")[0], line: "- [ ] A") == "1. [ ] Uno\n   - [ ] A\n2. [ ] Dos")
    let tab = t.first { $0.text == "Otra" }!
    #expect(Edit.addSubtask(nested, to: tab, line: "- [ ] B")?.contains("\t- [ ] Con tabulador\n\t- [ ] B\nTexto") == true)
}

@Test func aRepeatedTaskTakesItsSubtasksAlong() throws {
    let day = try #require(DayKey.date("2026-12-23"))
    let note = "- [ ] Limpiar 📅 2026-12-23 🔁 every week\n  - [x] Baño [completion:: 2026-12-22]\n  - [ ] Cocina 📅 2026-12-24\n- [ ] Otra"
    let t = Parse.tasks(note, file: "")
    let out = Parse.tasks(try #require(Edit.completeRecurring(note, task: t[0], today: day)), file: "")
    #expect(out.map(\.text) == ["Limpiar", "Baño", "Cocina", "Limpiar", "Baño", "Cocina", "Otra"])
    #expect(out.prefix(3).allSatisfy(\.done) && out.dropFirst(3).allSatisfy { !$0.done })
    #expect(out[3].due == DayKey.date("2026-12-30") && out[5].due == DayKey.date("2026-12-31") && out[3].subTotal == 2 && out[0].subDone == 2)
}

@MainActor @Test func severalTasksChangeInOneUndo() throws {
    let root = try syntheticVault()
    try "- [ ] igual\n- [ ] igual\n- [ ] repite 📅 \(isoDay(0)) 🔁 every day\n- [ ] madre\n  - [ ] hija\n- [ ] fin\n".write(to: root.appendingPathComponent("Notas/Uno.md"), atomically: true, encoding: .utf8)
    try "- [ ] lejos\n".write(to: root.appendingPathComponent("Notas/Dos.md"), atomically: true, encoding: .utf8)
    let store = Store(root: root)
    let one = store.read("Notas/Uno.md"), two = store.read("Notas/Dos.md")
    let mine = store.tasks.filter { ["Notas/Uno.md", "Notas/Dos.md"].contains($0.file) }
    store.reschedule(mine, to: DayKey.today())
    #expect(store.tasks(in: "Notas/Uno.md").allSatisfy { $0.due == DayKey.today() } && store.tasks(in: "Notas/Dos.md").first?.due == DayKey.today())
    store.undo()
    #expect(store.read("Notas/Uno.md") == one && store.read("Notas/Dos.md") == two)
    // completar: las dos iguales, la que se repite deja la siguiente y nada se mezcla
    store.changeTasks(mine.filter { $0.text != "fin" }) { Edit.complete($0, task: $1) }
    #expect(store.tasks(in: "Notas/Uno.md").filter { !$0.done }.map(\.text) == ["repite", "fin"])
    store.undo()
    // borrar la madre y la hija a la vez no se lleva otra línea
    store.changeTasks(mine.filter { $0.text != "fin" && $0.text != "repite" }) { Edit.deleteTask($0, task: $1) }
    #expect(store.tasks(in: "Notas/Uno.md").map(\.text) == ["repite", "fin"] && store.tasks(in: "Notas/Dos.md").isEmpty)
    store.undo()
    #expect(store.read("Notas/Uno.md") == one)
}

@Test func projectTasksGoToTheProjectNote() {
    let template = NoteTemplates.body("Proyecto", title: "Web")
    let first = Edit.addNoteTask(template, line: "- [ ] Dominio")
    #expect(first?.contains("## Siguientes acciones\n- [ ] Dominio\n") == true && first?.contains("- [ ] \n") == false)
    #expect(Edit.addNoteTask("- [ ] a\n  - [ ] b\n\nfin", line: "- [ ] c") == "- [ ] a\n  - [ ] b\n- [ ] c\n\nfin")
    #expect(Edit.addNoteTask("# P\n\nTexto\n", line: "- [ ] c")?.contains("## Tareas\n- [ ] c") == true)
}

@Test func outlineMatchesWhatIsPainted() {
    let note = "---\ntipo: x\n# no: cuenta\n---\n# Uno\n```\n# código\n```\n## Dos **b**\n#etiqueta\n   ### Tres\n#### \n> # cita\n| # a |\n| --- |\nfin"
    let painted = MDParser.blocks(note).compactMap { b -> String? in if case .heading(let l, let t) = b { "\(l) \(t)" } else { nil } }
    let items = NoteOutline.items(note)
    #expect(items.map { "\($0.level) \($0.title)" } == painted && items.count == 3)
    for text in [note, note.replacingOccurrences(of: "\n", with: "\r\n")] {
        for i in NoteOutline.items(text) {
            let from = text.index(text.startIndex, offsetBy: NoteOutline.offset(ofLine: i.line, in: text))
            #expect(text[from...].drop { $0 == " " }.hasPrefix(String(repeating: "#", count: i.level) + " " + i.title.prefix(3)))
        }
    }
    #expect(NoteOutline.items("sin títulos").isEmpty && NoteOutline.items("---\n---").isEmpty && NoteOutline.offset(ofLine: 99, in: "ab") == 2)
}

@Test func selectedLinesBecomeTasks() throws {
    let day = try #require(DayKey.date("2026-12-28"))
    let text = "---\na: b\n---\n# Plan\n- pan\n\n  2. leche\n- [ ] ya 📅 2026-01-01 ⏫\n- [x] hecha\n| t |\nsuelto\nfuera"
    let all = 0..<(text.count - 5)                                        // hasta el principio de «fuera», sin ella
    let r = try #require(EditorOps.makeTasks(text, selection: all, due: day))
    #expect(r.text == "---\na: b\n---\n# Plan\n- [ ] pan 📅 2026-12-28\n\n  - [ ] leche 📅 2026-12-28\n- [ ] ya ⏫ 📅 2026-12-28\n- [x] hecha\n| t |\n- [ ] suelto 📅 2026-12-28\nfuera")
    #expect(r.caret == r.text.count - 6)
    // sin selección, la línea del cursor; sin fecha, una tarea que ya lo es no cambia
    #expect(EditorOps.makeTasks("uno\ndos", selection: 5..<5, due: nil) == .init(text: "uno\n- [ ] dos", caret: 13))
    #expect(EditorOps.makeTasks("- [ ] a 📅 2026-01-01", selection: 0..<3, due: nil) == nil)
    #expect(EditorOps.makeTasks("a", selection: nil, due: day) == nil && EditorOps.makeTasks("", selection: 0..<0, due: day) == nil)
}

@Test func theHabitYearCountsDaysAndStreaks() throws {
    func d(_ s: String) -> Date { DayKey.date(s)! }
    let marks = [true, true, true, false, true, true, false]
    let reviews = ["2026-W52": WeekReview(key: "2026-W52", exists: true, habits: [HabitWeek(name: "Agua", days: marks), HabitWeek(name: "Leer", days: [true, true, false, false, true, true, false])])]
    let days = HabitDays.between(d("2026-12-19"), d("2026-12-27"), reviews: reviews)
    #expect(days.count == 9 && days[0].total == 0 && days[2] == HabitDay(date: d("2026-12-21"), done: 2, total: 2))
    let today = d("2026-12-23")                                           // miércoles, a medias: cuenta en el porcentaje, no corta la racha
    let past = HabitDays.elapsed(days, today: today)
    #expect(past.last?.date == today && HabitDays.rate(past) == 5.0 / 6)
    #expect(HabitDays.streaks(past, today: today) == (2, 2))
    let water = HabitDays.elapsed(HabitDays.between(d("2026-12-19"), d("2026-12-27"), reviews: reviews, habit: "agua"), today: d("2026-12-26"))
    #expect(HabitDays.streaks(water, today: d("2026-12-26")) == (2, 3) && HabitDays.rate(water) == 5.0 / 6)
    #expect(HabitDays.rate([]) == nil && HabitDays.streaks([], today: today) == (0, 0))
    // la semana 53 y el cambio de año caen en su nota
    let edge = ["2026-W53": WeekReview(key: "2026-W53", exists: true, habits: [HabitWeek(name: "A", days: [Bool](repeating: true, count: 7))])]
    #expect(HabitDays.between(d("2026-12-28"), d("2027-01-04"), reviews: edge).map(\.done) == [1, 1, 1, 1, 1, 1, 1, 0])
    // el cuadro que se pulsa
    let year = HabitDays.between(d("2026-01-01"), d("2026-12-31"), reviews: [:])
    #expect(HabitYearCard.day(at: CGPoint(x: 19, y: 16 + 3 * 12 + 1), days: year, lead: 3, side: 12)?.date == d("2026-01-01"))
    #expect(HabitYearCard.day(at: CGPoint(x: 19, y: 17), days: year, lead: 3, side: 12) == nil && HabitYearCard.day(at: CGPoint(x: 5, y: 40), days: year, lead: 3, side: 12) == nil)
}

@MainActor @Test func monthsCompareTheSameDays() throws {
    let root = try syntheticVault()
    try "- [x] a [completion:: 2026-11-03]\n- [x] b [completion:: 2026-11-28]\n- [x] c [completion:: 2026-12-01]\n".write(to: root.appendingPathComponent("Notas/T.md"), atomically: true, encoding: .utf8)
    let store = Store(root: root)
    store.addWeight(date: DayKey.date("2026-11-10")!, kg: 100, note: "")
    store.addWeight(date: DayKey.date("2026-11-29")!, kg: 98, note: "")
    func stats(_ a: String, _ b: String) -> MonthStats { store.monthStats(from: DayKey.date(a)!, to: DayKey.date(b)!) }
    let whole = stats("2026-11-01", "2026-11-30"), part = stats("2026-11-01", "2026-11-23")
    #expect(whole.done == 2 && part.done == 1 && whole.weightDelta == -3 && part.weightDelta == -1 && part.weighings == 1)
    #expect(stats("2026-12-01", "2026-12-31").done == 1 && stats("2020-01-01", "2020-01-31") == MonthStats())
}

/// La barra de selección, las subtareas desplegadas y el menú se pintan y caben a 700 pt.
@MainActor @Test func newPiecesFitTheNarrowestScreen() throws {
    let store = Store(root: try syntheticVault())
    _ = NSApplication.shared
    store.addTask("Madre", due: DayKey.today())
    store.addSubtask(NaturalDate.extractTask("Hija", today: DayKey.today()), to: try #require(store.tasks.first { $0.text == "Madre" }))
    let mother = try #require(store.tasks.first { $0.text == "Madre" })
    #expect(mother.subTotal == 1)
    store.createMenu()
    func width(_ v: some View, _ w: CGFloat) -> CGFloat { NSHostingController(rootView: v.environment(store)).sizeThatFits(in: CGSize(width: w, height: 900)).width }
    #expect(width(SubtaskList(task: mother, adding: .constant(true)), 300) <= 301)
    #expect(width(TaskEditor(task: mother) {}, 276) <= 277)
    #expect(width(HabitYearCard { _ in }, 652) <= 653)
    #expect(width(CompraView(), 700) <= 701 && width(MesView(), 700) <= 701 && width(ProyectosView(), 700) <= 701)
}
