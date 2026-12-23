import Foundation
import Testing
@testable import VOTsidian

// Lo común a todos los módulos: altas, tarjetas de Inicio, avisos, calendario, archivos importados y números absurdos.

@Test func newModulesAreHiddenOnlyWhenNothingExistsYet() {
    let everything = Module.allCases.map(\.rawValue)
    // antes de que la app recordara cuáles conocía, se parte de los de siempre: el único más nuevo es Renta
    #expect(Module.original == Set(Module.allCases).subtracting([.renta]) && Module.arrivals(known: nil, hasNotes: { _ in false }) == [.renta])
    #expect(Module.arrivals(known: everything, hasNotes: { _ in false }).isEmpty)
    #expect(Module.arrivals(known: ["peso", "casa"], hasNotes: { _ in false }).count == Module.allCases.count - 2)
    #expect(!Module.arrivals(known: ["peso"], hasNotes: { $0 == .casa }).contains(.casa))   // si ya hay nota, se queda
    // una lista guardada con módulos que ya no existen no estorba
    #expect(Module.arrivals(known: everything + ["gastos", "finanzas", "vehiculo"], hasNotes: { _ in false }).isEmpty)
}

@MainActor @Test func registeringNewModulesHidesAndAnnouncesThemOnce() throws {
    // Nombre fijo: macOS deja el .plist vacío en Preferencias aunque se borre el dominio, y con un UUID se acumulaba uno nuevo en cada pasada.
    let suite = "VOTsidianTests-modulos"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    func vault(_ files: [String: String]) throws -> Store {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("vault-\(UUID().uuidString)/V")
        for (rel, text) in files {
            let url = dir.appendingPathComponent(rel)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
        return Store(root: dir)
    }
    // carpeta ya configurada que solo conocía algunos: los demás se ocultan y se avisa, una sola vez
    defaults.set(Module.allCases.filter { $0 != .moda && $0 != .casa }.map(\.rawValue) + ["prestamos"], forKey: "knownModules")
    let store = try vault([VaultPath.peso: pesoFixture])
    store.modulesConfigured = true
    store.registerNewModules(defaults: defaults)
    #expect(store.hiddenModules == [.moda, .casa])
    #expect(store.message?.hasPrefix("Módulos nuevos: Casa, Ropa.") == true)
    #expect(defaults.stringArray(forKey: "knownModules") == Module.allCases.map(\.rawValue))
    store.message = nil
    store.hiddenModules = []                      // el usuario los activa
    store.registerNewModules(defaults: defaults)
    #expect(store.hiddenModules.isEmpty && store.message == nil)
    // carpeta nueva sin configurar: lo decide el asistente, no se toca nada
    defaults.set(["peso"], forKey: "knownModules")
    let fresh = try vault(["Notas/A.md": "# A\n"])
    fresh.registerNewModules(defaults: defaults)
    #expect(fresh.hiddenModules.isEmpty && fresh.message == nil)
}

/// Quien venía de una versión con Gastos, Vehículo, Viajes… tiene sus nombres guardados en las preferencias.
@MainActor @Test func savedNamesOfRemovedScreensAreIgnored() throws {
    #expect(["gastos", "finanzas", "vehiculo", "viajes", "lecturas", "tramites", "prestamos", "suscripciones"].compactMap(Module.init).isEmpty)
    #expect(["Gastos", "Finanzas", "Vehículo", "Viajes", "Objetivos"].compactMap(Screen.init).isEmpty)
    #expect(Pins.parse("Gastos|Mi día|Vehículo|Notas") == [.dia, .notas])
    let home = HomeLayout(raw: "atencion:1,gastos:1,vehiculo:1,peso:0")
    #expect(home.items.prefix(2).map(\.card) == [.atencion, .peso] && home.items.count == HomeCard.allCases.count)
    // sus notas siguen siendo notas normales: se leen, se buscan y conservan sus tareas
    let root = try syntheticVault()
    for (rel, text) in ["Finanzas/Gastos/2026-10.md": "---\ntipo: presupuesto\n---\n# Gastos\n", "Vehículo/Vehículo.md": "---\ntipo: vehiculo\n---\n# Coche\n- [ ] pasar la ITV\n"] {
        let url = root.appendingPathComponent(rel)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }
    let store = Store(root: root)
    #expect(store.notes.contains { $0.path == "Finanzas/Gastos/2026-10.md" } && store.tasks.contains { $0.text == "pasar la ITV" })
    _ = store.open(link: URL(string: "votsidian://note/Veh%C3%ADculo")!)
    #expect(store.pendingNote == "Vehículo/Vehículo.md")
    try renderAllScreens(store)
}

@MainActor @Test func hiddenModulesLeaveTheCalendar() throws {
    let store = Store(root: try syntheticVault())
    let today = DayKey.today()
    func titles() -> [String] { store.agenda(from: today, to: DayKey.adding(days: 30, to: today)).values.joined().map(\.title) }
    #expect(titles().contains { $0.contains("Vacuna") })
    // ocultar un módulo lo quita al momento (la agenda guardada se descarta), y mostrarlo lo devuelve
    store.hiddenModules.insert(.mascota)
    #expect(!titles().contains { $0.contains("Vacuna") })
    store.hiddenModules = []
    #expect(titles().contains { $0.contains("Vacuna") })
    // lo que no es de ningún módulo se queda: tareas y notas del día
    store.hiddenModules = Set(Module.allCases)
    store.addTask("sigo aquí", due: today, recurrence: nil, priority: 0)
    #expect(titles().contains("sigo aquí"))
}

@MainActor @Test func importedFilesNeverOverwriteAnything() throws {
    let store = Store(root: try syntheticVault())
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("import-\(UUID().uuidString)")
    let dir = tmp.appendingPathComponent("Análisis")
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    let a = tmp.appendingPathComponent("sangre.pdf"), other = tmp.appendingPathComponent("otro/sangre.pdf")
    try Data("uno".utf8).write(to: a)
    try FileManager.default.createDirectory(at: other.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("dos".utf8).write(to: other)
    func data(_ u: URL) throws -> Data { try Data(contentsOf: u) }
    func count() throws -> Int { try FileManager.default.contentsOfDirectory(atPath: dir.path).count }
    // la primera vez se copia (y se crea la carpeta)
    let first = try #require(store.importFile(a, to: dir))
    let firstData = try data(first)
    #expect(first.lastPathComponent == "sangre.pdf" && firstData == Data("uno".utf8))
    // el mismo archivo otra vez: se reutiliza, no se duplica
    #expect(store.importFile(a, to: dir) == first)
    let afterSame = try count()
    #expect(afterSame == 1)
    // otro archivo con el mismo nombre: se numera y el primero queda como estaba
    let second = try #require(store.importFile(other, to: dir))
    let (kept, added) = (try data(first), try data(second))
    #expect(second.lastPathComponent == "sangre 2.pdf" && kept == Data("uno".utf8) && added == Data("dos".utf8))
    #expect(store.importFile(other, to: dir) == second)
    // con nombre propio (fotos con la fecha delante)
    #expect(store.importFile(a, to: dir, as: "2026-10-24-sangre.pdf")?.lastPathComponent == "2026-10-24-sangre.pdf")
    // si no se puede, devuelve nil y lo dice
    store.message = nil
    #expect(store.importFile(tmp.appendingPathComponent("no-existe.pdf"), to: dir) == nil && store.message?.hasPrefix("No se pudo copiar no-existe.pdf") == true)
}

@MainActor @Test func absurdNumbersNeverCrash() throws {
    let huge = "99999999999999999999999999", tiny = "0,0000001"
    for n in [huge, "-\(huge)", "1e400", "nan", "inf", tiny] {
        _ = (Parse.medicacion("| Medicamento | Dosis | Forma | Cada |\n| - | - | - | - |\n| A | 1 mg | Pastilla | \(n) |\n| B | 1 mg | Pastilla | cada \(n) semanas |").meds.map(\.every))
        for verb in ["animo", "peso", "dormi", "cintura", "tarea"] { _ = QuickCommand.parse("\(verb) \(n)") }
        _ = (Money.format(Double(n) ?? 1e30), Money.parse(n), MD.int(Double(n)), QuickWeightField.kg(n))
    }
    // los valores razonables siguen siendo los que eran
    #expect(MD.int(5) == 5 && MD.int(-3) == -3 && MD.int(1e12) == nil && MD.int(.nan) == nil && MD.int(.infinity) == nil && MD.int(nil) == nil)
    #expect(QuickCommand.parse("animo 4") == nil)   // el ánimo ya no se lleva
}
