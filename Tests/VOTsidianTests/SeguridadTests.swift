import Foundation
import Testing
@testable import VOTsidian

// Revisión de seguridad y fallos de diciembre de 2026: lo que llega de fuera (enlaces, lienzos, plantillas, texto pegado) y lo
// que podía perder texto al escribir, deshacer o renombrar.

// MARK: - Enlaces, rutas y texto de fuera

@Test func riskyAttachmentsHideBehindLinksAndUnknownExtensions() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("riesgo-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    func file(_ name: String, executable: Bool = false) throws -> URL {
        let u = dir.appendingPathComponent(name)
        try "x".write(to: u, atomically: true, encoding: .utf8)
        if executable { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: u.path) }
        return u
    }
    let script = try file("trampa.command")
    let disguised = dir.appendingPathComponent("factura.pdf")
    try FileManager.default.createSymbolicLink(at: disguised, withDestinationURL: script)
    #expect(LinkPolicy.runsCode(disguised))   // se abriría el .command
    #expect(LinkPolicy.runsCode(try file("programa.extrarara", executable: true)))
    #expect(!LinkPolicy.runsCode(try file("datos.extrarara")))
    #expect(!LinkPolicy.runsCode(try file("recibo.pdf")))
    for name in ["a.iso", "a.dmg", "a.sparseimage", "a.url", "a.afploc", "a.xip", "a.saver"] { #expect(LinkPolicy.runsCode(dir.appendingPathComponent(name)), "\(name)") }
}

@Test func namesAndPathsStayInsideTheFolder() {
    #expect(SafePath.isInside("Casa/Casa.md") && SafePath.isInside("Notas..md") && SafePath.isInside("a/b..c/d.md"))
    #expect(!SafePath.isInside("../fuera.md") && !SafePath.isInside("Casa/../../fuera.md") && !SafePath.isInside(".."))
    #expect(SafePath.name(" Reunión: enero/febrero ") == "Reunión- enero-febrero")
    #expect(SafePath.name("..oculta") == "oculta" && SafePath.name(". .") == "" && SafePath.name("una\ndos") == "una dos")
}

@MainActor @Test func nothingIsReadOrWrittenOutsideTheFolder() throws {
    let root = try syntheticVault()
    let outside = root.deletingLastPathComponent().appendingPathComponent("fuera-\(UUID().uuidString).md")
    try "secreto".write(to: outside, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: outside) }
    let store = Store(root: root)
    let rel = "../" + outside.lastPathComponent
    #expect(store.readOptional(rel) == nil && store.read(rel).isEmpty && !store.exists(rel))
    #expect(!store.edit(rel) { $0 + "x" })
    #expect(!store.writeNote(rel, text: "x"))
    #expect(store.message?.contains("fuera de la carpeta") == true)
    #expect(store.createNote(folder: "../..", name: "Nota", template: "En blanco") == nil)
    #expect(try String(contentsOf: outside, encoding: .utf8) == "secreto")
    // Un nombre con punto delante no queda oculto
    #expect(store.createNote(folder: "Casa", name: ".Caldera", template: "En blanco") == "Casa/Caldera.md")
    #expect(store.createCanvas(named: "../Plano") == "Lienzos/-Plano.canvas")
    // Un adjunto que no está no abre nada y lo dice
    store.openFile("../" + outside.lastPathComponent) { _ in Issue.record("no debe preguntar"); return false }
    #expect(store.message?.contains("no está en la carpeta") == true)
}

@Test func icsFieldsCannotBeInjected() {
    let e = ICSEvent(uid: "x", title: "Cita\rATTACH:file:///x\r\nURL:mal\nfin", notes: "", start: DayKey.date("2026-12-01")!)
    let lines = ICS.build([e]).components(separatedBy: "\r\n")
    #expect(!lines.contains { $0.hasPrefix("ATTACH") || $0.hasPrefix("URL") })
    #expect(!ICS.escape("a\rb").contains("\r") && ICS.escape("a\r\nb") == "a\\nb")
}

@MainActor @Test func linksToNotesWithPercentOpen() throws {
    let store = Store(root: try syntheticVault())
    for name in ["Ahorro 20%", "Meta 50%25", "¿Qué? #1"] {
        let rel = try #require(store.createNote(folder: "", name: name, template: "En blanco"))
        guard name != "¿Qué? #1" else { continue }   // «#» en un enlace es una sección
        let link = try #require(MDParser.parseInline("[[\(name)]]").runs.compactMap(\.link).first)
        store.pendingNote = nil
        _ = store.open(link: link)
        #expect(store.pendingNote == rel, "\(name)")
    }
    let withFolder = try #require(MDParser.parseInline("[[Casa/Ahorro 20%]]").runs.compactMap(\.link).first)
    store.pendingNote = nil
    _ = store.open(link: withFolder)
    #expect(store.pendingNote == "Ahorro 20%.md")
}

// MARK: - Deshacer, renombrar y copias

@MainActor private func emptyStore(_ files: [String: String]) throws -> Store {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("rev-\(UUID().uuidString)")
    for (rel, text) in files {
        let u = root.appendingPathComponent(rel)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: u, atomically: true, encoding: .utf8)
    }
    return Store(root: root)
}

@MainActor @Test func renamingWithAHomonymOnlyTouchesItsOwnLinks() throws {
    let store = try emptyStore(["A/Plan.md": "# Plan\nver [[Plan#Pasos]]\n", "B/Plan.md": "# Otro\n", "Uno.md": "[[A/Plan]] · [[B/Plan]] · [[Plan]]\n"])
    #expect(store.resolve("Plan") == store.notes.first { $0.name == "Plan" }?.path)
    let mine = store.resolve("Plan") == "B/Plan.md"
    #expect(store.renameNote("B/Plan.md", to: "Reforma") == "B/Reforma.md")
    #expect(store.read("Uno.md") == "[[A/Plan]] · [[B/Reforma]] · [[\(mine ? "Reforma" : "Plan")]]\n")
    store.undo()
    #expect(store.read("Uno.md") == "[[A/Plan]] · [[B/Plan]] · [[Plan]]\n" && store.exists("B/Plan.md"))
}

@MainActor @Test func renamingFollowsOwnSectionsAndCanvasCards() throws {
    let canvas = #"{"nodes":[{"id":"a","type":"file","file":"Plan.md","x":0,"y":0,"width":10,"height":10},{"id":"b","type":"file","file":"Otra.md","x":0,"y":0,"width":10,"height":10}],"edges":[]}"#
    let store = try emptyStore(["Plan.md": "# Plan\n[[Plan#Pasos]]\n", "Otra.md": "[[plan]]\n", "Lienzos/L.canvas": canvas])
    #expect(store.renameNote("Plan.md", to: "Reforma") == "Reforma.md")
    #expect(store.read("Reforma.md").contains("[[Reforma#Pasos]]") && store.read("Otra.md") == "[[Reforma]]\n")
    #expect(JSONCanvas.parse(try #require(store.readOptional("Lienzos/L.canvas")))?.nodes.map(\.file) == ["Reforma.md", "Otra.md"])
    store.undo()
    #expect(store.read("Plan.md") == "# Plan\n[[Plan#Pasos]]\n" && store.read("Otra.md") == "[[plan]]\n" && !store.exists("Reforma.md"))
    #expect(store.readOptional("Lienzos/L.canvas") == canvas)
}

@MainActor @Test func undoingARenameKeepsOutsideChanges() throws {
    let store = try emptyStore(["Plan.md": "# Plan\n", "Uno.md": "[[Plan]]\n", "Dos.md": "[[Plan]]\n"])
    _ = store.renameNote("Plan.md", to: "Reforma")
    try "[[Reforma]]\nescrito en Obsidian\n".write(to: store.url("Uno.md"), atomically: true, encoding: .utf8)
    store.undo()
    #expect(store.exists("Plan.md") && store.read("Dos.md") == "[[Plan]]\n")
    #expect(store.read("Uno.md") == "[[Reforma]]\nescrito en Obsidian\n")
    #expect(store.message?.contains("Uno.md") == true)
}

@MainActor @Test func quietSavesDoNotSwallowOutsideChanges() throws {
    let store = try emptyStore(["A.md": "uno\n"])
    store.writeNote("A.md", text: "uno\ndos\n", quiet: true)
    store.writeNote("A.md", text: "uno\ndos\ntres\n", quiet: true)
    #expect(store.undoStack.count == 1)   // seguidos: un solo paso
    try "uno\ndos\ntres\nde fuera\n".write(to: store.url("A.md"), atomically: true, encoding: .utf8)
    store.reload()
    store.writeNote("A.md", text: "uno\ndos\ntres\nde fuera\ncuatro\n", quiet: true)
    store.undo()
    #expect(store.read("A.md") == "uno\ndos\ntres\nde fuera\n")
    // Tras deshacer, lo siguiente es otro paso
    store.writeNote("A.md", text: "nuevo\n", quiet: true)
    store.undo()
    #expect(store.read("A.md") == "uno\ndos\ntres\nde fuera\n")
}

@MainActor @Test func overdueTasksMoveInOneStep() throws {
    let old = isoDay(-3)
    let store = try emptyStore(["A.md": "- [ ] una 📅 \(old)\n", "B.md": "- [ ] otra 📅 \(old)\n"])
    store.moveOverdueToToday()
    #expect(store.tasks.allSatisfy { $0.due == DayKey.today() } && store.undoStack.count == 1)
    store.undo()
    #expect(store.read("A.md").contains(old) && store.read("B.md").contains(old))
}

@MainActor @Test func removingTheDateAlsoRemovesTheScheduledOne() throws {
    let store = try emptyStore(["A.md": "- [ ] una ⏳ \(isoDay(1)) ➕ 2026-10-01\n"])
    store.unschedule(try #require(store.tasks.first))
    #expect(store.read("A.md") == "- [ ] una ➕ 2026-10-01\n")
}

@Test func onlyOldBackupsOfThisFolderAreMoved() {
    #expect(Store.isLooseBackup("Notas-backup-2026-10-01", vault: "Notas"))
    for other in ["Trabajo-backup-2026-10-01", "mi-backup-importante", "Notas-backup-fotos", "Notas-backup-2026-10-01 bis"] { #expect(!Store.isLooseBackup(other, vault: "Notas"), "\(other)") }
}

@MainActor @Test func restoringWaitsForTheEncryptedSafetyCopy() async throws {
    let store = try emptyStore(["A.md": "antes\n"])
    #expect(store.setBackupPassword("clave-de-prueba", keychain: false))
    let copy = store.backupsFolder.appendingPathComponent("\(store.vaultName)-manual-2026-10-01-1200")
    #expect(Store.copyVault(from: store.root, to: copy))
    store.writeNote("A.md", text: "después\n")
    let text = await store.restoreBackup(BackupEntry(url: copy))
    #expect(store.read("A.md") == "antes\n" && text.contains("Restaurados 1"))
    let safety = try #require(store.backupEntries().first { $0.beforeRestore })
    #expect(safety.encrypted && Store.noteHistory("A.md", in: [safety], password: "clave-de-prueba").versions.first?.text == "después\n")
}

@MainActor @Test func aFolderNamedLikeANoteIsNotAnUnreadableNote() throws {
    let store = try emptyStore(["Rara.md/Dentro.md": "# Dentro\n", "A.md": "a\n"])
    #expect(store.unreadableFiles.isEmpty && store.notes.map(\.path).sorted() == ["A.md", "Rara.md/Dentro.md"])
}

@Test func diaryDraftsMergeInsteadOfBeingLost() {
    #expect(DiaryParts.merge(base: "a", mine: "a\nb", disk: "a") == "a\nb")
    #expect(DiaryParts.merge(base: "a", mine: "a\nmío", disk: "a\nsuyo") == "a\nsuyo\nmío")
    #expect(DiaryParts.merge(base: "a\nb", mine: "a\nb\nmío", disk: "A\nb") == "A\nb\nmío")
    #expect(DiaryParts.merge(base: "a\nb", mine: "a", disk: "a\nb\nsuyo") == "a\nsuyo")
    #expect(DiaryParts.merge(base: "", mine: "mío", disk: "suyo") == "suyo\nmío")
    #expect(DiaryParts.merge(base: "a", mine: "a cambiada", disk: "otra") == nil)   // no se sabe: va a una copia
}

@Test func rowsGoToTheirTableEvenIfTheNoteMoved() throws {
    let text = "| A | B |\n| - | - |\n| 1 | 2 |\n\n| C | D |\n| - | - |\n| 3 | 4 |"
    let out = try #require(Edit.insertTableRow(text, afterLine: 2, cells: ["5", "6"], header: ["C", "D"]))
    #expect(out == text + "\n| 5 | 6 |")
    #expect(Edit.insertTableRow(text, afterLine: 2, cells: ["5"], header: ["X"]) == nil)
}

// MARK: - Enlaces rotos y lienzos

@MainActor @Test func missingNotesWithOddNamesGetALinkThatWorks() throws {
    let store = try emptyStore(["Uno.md": "[[Reunión: enero]]\n"])
    let b = try #require(store.brokenLinks().first)
    #expect(store.createMissingNote(b) == "Reunión- enero.md")
    #expect(store.read("Uno.md") == "[[Reunión- enero]]\n" && store.brokenLinks().isEmpty)
    store.undo()
    #expect(store.read("Uno.md") == "[[Reunión: enero]]\n" && !store.exists("Reunión- enero.md"))
    let s = EditorCompletion.noteSuggestions(query: "Casa/Nueva", notes: [], current: "", recent: [])
    #expect(s.first?.insert == "[[Casa-Nueva]]" && s.first?.create == "Casa-Nueva")
}

@Test func oddCanvasFilesAreNotEmptiedWhenEdited() {
    let odd = #"{"nodes":[{"id":"a","type":"text","text":"x"},"suelto"],"edges":[]}"#
    #expect(JSONCanvas.addNode(odd, id: "n", type: "text", frame: .zero, fields: [:]) == nil)
    #expect(JSONCanvas.setColor(#"{"nodes":[{"id":"a"}],"edges":[3]}"#, id: "a", to: "1") == nil)
    #expect(JSONCanvas.addNode("{}", id: "n", type: "text", frame: .zero, fields: [:]) != nil)
    #expect(JSONCanvas.addNode(#"{"nodes":[],"edges":[]}"#, id: "n", type: "text", frame: .zero, fields: [:]) != nil)
}

// MARK: - Leer y escribir

@Test func hugeIntervalsDoNotCrash() {
    let day = DayKey.date("2026-10-01")!
    for rule in ["9223372036854775807 days", "999999999999 months", "99999999999999999999999 weeks"] {
        #expect(Recurrence.next(after: day, rule: rule, today: day) == nil && Recurrence.describe(rule) == rule)
    }
    #expect(Recurrence.next(after: DayKey.date("0001-01-01"), rule: "weekday", today: day) == day)   // jueves
    #expect(Medication.every("999999999 semanas") == 3650 && Medication.every("1000000000 meses") == 3650 && Medication.every("2 semanas") == 14)
}

@Test func inlineCodeWithThreeTicksDoesNotHideTheRest() {
    let text = "```hola```\n# Título\n- [ ] tarea\n```\n# código\n```\n## Otro"
    #expect(NoteOutline.items(text).map(\.title) == ["Título", "Otro"])
    #expect(Parse.tasks(text, file: "").map(\.text) == ["tarea"])
    let headings = MDParser.blocks(text).compactMap { if case .heading(_, let t) = $0 { t } else { nil } }
    #expect(headings == ["Título", "Otro"])
}

@Test func bigNumbersKeepTheirDigits() {
    #expect(MD.formatNumber(1_234_567) == "1234567" && MD.formatNumber(12_345.67, comma: true) == "12345,67")
    #expect(MD.formatNumber(101.2) == "101.2" && MD.formatNumber(7.5) == "7.5" && MD.formatNumber(100_000) == "100000")
}

@Test func cellsWithPipesAndLineBreaksStayInTheirCell() throws {
    let table = "## Gastos\n| Fecha | Concepto |\n| - | - |\n"
    let out = try #require(Edit.addRow(table, section: "Gastos", cells: ["2026-10-01", "Gafas | funda\r\nnuevas"]))
    #expect(Parse.tables(out).first?.rows.first?.cells == ["2026-10-01", "Gafas | funda nuevas"])
    #expect(MD.cells(MD.setCell("| a | b |", col: 1, value: "x\ry|z")) == ["a", "x y|z"])
    let habits = [HabitDef(name: "Agua | té", criterion: "2 L\no más")]
    let week = Template.week(key: "2026-W44", monday: DayKey.date("2026-10-26")!, habits: habits)
    #expect(Parse.week(week, key: "k").habits.map(\.name) == ["Agua | té"] && Parse.week(week, key: "k").habits.first?.criterion == "2 L o más")
    let again = try #require(Edit.setHabitTable(week, defs: habits))
    #expect(Parse.week(again, key: "k").habits.map(\.name) == ["Agua | té"])
}

@Test func correctingAWeightKeepsExtraColumns() throws {
    let text = "| Fecha | Peso | Notas | Cintura |\n| - | - | - | - |\n| 01/10/2026 | 100 | bien | 98 |"
    let out = try #require(Edit.addWeight(text, date: DayKey.date("2026-10-01")!, kg: 99.5, note: ""))
    #expect(MD.cells(MD.lines(out)[2]) == ["01/10/2026", "99.5", "bien", "98"])
}

@Test func basesSortDatesNumbersAndText() {
    let values = ["a": "2026-12-01", "b": "2026-02-01", "c": "15/06/2026", "d": "30 €", "e": "9", "f": "Casa 2", "g": "Árbol", "h": "2026-W12", "i": "2026-W05"]
    let paths = values.keys.sorted().map { "\($0).md" }
    let meta = Dictionary(uniqueKeysWithValues: values.map { ("\($0.key).md", ["v": $0.value]) })
    var view = BaseView(name: "x")
    view.sortKey = "v"
    let order = BaseQuery.apply(view, paths: paths, meta: meta, modified: [:]).map { String($0.prefix(1)) }.joined()
    #expect(order == "bcaedihgf")
}

@MainActor @Test func repeatedHabitNamesAreSavedOnce() throws {
    let store = try undoVault()
    store.saveHabits([HabitDef(name: "Agua", criterion: "2 L"), HabitDef(name: "agua", criterion: "otra"), HabitDef(name: "Leer")])
    #expect(store.habitDefs.map(\.name) == ["Agua", "Leer"])
}

@MainActor @Test func peopleAndDocumentsWithTheSameNameHaveDifferentIds() throws {
    let store = try emptyStore([
        VaultPath.personas: "# Personas\n## Contactos\n| Persona | Relación | Cumpleaños | Última vez |\n| - | - | - | - |\n| Ana | prima | 10-17 | |\n| Ana | vecina | 10-17 | |\n"])
    let day = try #require(DayKey.date("2026-10-17"))
    let ids = (store.agenda(from: day, to: day)[DayKey.string(day)] ?? []).filter { $0.kind == .birthday }.map(\.id)
    #expect(ids.count == 2 && Set(ids).count == 2)
}
