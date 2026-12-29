import AppKit
import Foundation
import SwiftUI

// Notas y plantillas del usuario: crear, borrar, renombrar.
extension Store {
    // MARK: Notas

    /// Guarda el texto completo de una nota (editor).
    @discardableResult
    func writeNote(_ rel: String, text: String, quiet: Bool = false) -> Bool {
        guard insideFolder(rel) else { return false }
        let u = url(rel)
        // Si el archivo existe pero no se puede leer, no se sobrescribe: no sabríamos qué se pierde ni cómo deshacerlo.
        let exists = FileManager.default.fileExists(atPath: u.path)
        let previous = exists ? readOptional(rel) : nil
        if exists, previous == nil {
            Log.notes.error("No se pudo leer \(rel, privacy: .private) antes de escribirla; no se toca")
            message = "No pude leer \(rel). No se modificó."; return false
        }
        ensureBackup()
        do {
            try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: u, atomically: true, encoding: .utf8)
            message = nil
            record(rel, previous: previous, written: text, quiet: quiet)
        } catch {
            Log.notes.error("No se pudo guardar \(rel, privacy: .private): \(error.localizedDescription, privacy: .public)")
            message = "No se pudo guardar \(rel): \(error.localizedDescription)"; return false
        }
        if exists { reload(changed: [rel]) } else { reload() }
        return true
    }

    // MARK: Plantillas del usuario (carpeta Plantillas)

    static let templatesFolder = "Plantillas"

    func userTemplates() -> [String] {
        let items = (try? FileManager.default.contentsOfDirectory(at: url(Store.templatesFolder), includingPropertiesForKeys: nil)) ?? []
        return items.filter { $0.pathExtension == "md" && !$0.lastPathComponent.hasPrefix(".") }
            .map { $0.deletingPathExtension().lastPathComponent }.sorted()
    }

    struct TemplateQuestion: Identifiable, Equatable {
        var label: String
        var defaultValue: String
        var id: String { label }
    }

    /// Preguntas de una plantilla: `{{?Con quién}}` o `{{?Estado|pendiente}}` (con valor por defecto), sin repetir.
    func templateQuestions(_ name: String) -> [TemplateQuestion] {
        guard let raw = try? String(contentsOf: url("\(Store.templatesFolder)/\(name).md"), encoding: .utf8) else { return [] }
        var seen = Set<String>()
        return raw.matches(of: /\{\{\?([^}|]+)(?:\|([^}]*))?\}\}/).compactMap { m in
            let label = String(m.1).trimmingCharacters(in: .whitespaces)
            guard seen.insert(label).inserted else { return nil }
            return TemplateQuestion(label: label, defaultValue: m.2.map(String.init) ?? "")
        }
    }

    /// Texto de una plantilla del usuario con sus variables resueltas y su carpeta sugerida.
    func userTemplate(_ name: String, title: String, answers: [String: String] = [:]) -> (body: String, folder: String)? {
        guard var raw = try? String(contentsOf: url("\(Store.templatesFolder)/\(name).md"), encoding: .utf8) else { return nil }
        for m in raw.matches(of: /\{\{\?([^}|]+)(?:\|([^}]*))?\}\}/).reversed() {
            let label = String(m.1).trimmingCharacters(in: .whitespaces)
            let value = answers[label].flatMap { $0.isEmpty ? nil : $0 } ?? m.2.map(String.init) ?? ""
            raw.replaceSubrange(m.range, with: value)
        }
        let now = Date()
        var body = raw.replacingOccurrences(of: "{{titulo}}", with: title)
            .replacingOccurrences(of: "{{fecha}}", with: DayKey.string(now))
            .replacingOccurrences(of: "{{hora}}", with: Store.stamp("HH:mm"))
            .replacingOccurrences(of: "{{dia}}", with: DayKey.esLong(now, .dateTime.weekday(.wide)))
            .replacingOccurrences(of: "{{semana}}", with: DayKey.weekKey(now))
        var folder = ""
        var lines = MD.lines(body)
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
            for i in stride(from: end - 1, through: 1, by: -1) where lines[i].hasPrefix("plantilla_carpeta:") {
                folder = lines[i].dropFirst("plantilla_carpeta:".count).trimmingCharacters(in: .whitespaces)
                lines.remove(at: i)
            }
            body = lines.joined(separator: "\n")
        }
        return (body, folder)
    }

    /// Copia las plantillas de ejemplo que falten a la carpeta Plantillas. Las que ya existen no se tocan.
    func createSampleTemplates() {
        let samples = SampleTemplates.all
        do {
            try FileManager.default.createDirectory(at: url(Store.templatesFolder), withIntermediateDirectories: true)
            for (n, t) in samples where !FileManager.default.fileExists(atPath: url("\(Store.templatesFolder)/\(n).md").path) {
                try t.write(to: url("\(Store.templatesFolder)/\(n).md"), atomically: true, encoding: .utf8)
            }
        } catch { message = "No se pudieron crear las plantillas: \(error.localizedDescription)" }
        reload()
    }

    func createNote(folder: String, name: String, template: String, answers: [String: String] = [:]) -> String? {
        let clean = SafePath.name(name)
        let folder = folder.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard !clean.isEmpty else { return nil }
        let rel = (folder.isEmpty ? "" : folder + "/") + clean + ".md"
        // La carpeta puede venir de una plantilla (`plantilla_carpeta:`).
        guard insideFolder(rel) else { return nil }
        guard !FileManager.default.fileExists(atPath: url(rel).path) else { message = "Ya existe una nota llamada \(clean) en esa carpeta."; return nil }
        let body = NoteTemplates.names.contains(template) ? NoteTemplates.body(template, title: clean) : (userTemplate(template, title: clean, answers: answers)?.body ?? NoteTemplates.body("En blanco", title: clean))
        return writeNote(rel, text: body) ? rel : nil
    }

    /// Mueve la nota a la papelera y convierte en texto los enlaces que apuntaban a ella.
    func trashNote(_ rel: String) {
        ensureBackup()
        let name = ((rel as NSString).lastPathComponent as NSString).deletingPathExtension
        pinned.removeAll { $0 == rel }
        var trashed: NSURL?
        do { try FileManager.default.trashItem(at: url(rel), resultingItemURL: &trashed); message = nil }
        catch { message = "No se pudo mover a la papelera: \(error.localizedDescription)"; return }
        // Si queda otra nota con el mismo nombre, los enlaces por nombre pasan a ser suyos: no se quitan.
        let homonym = notes.contains { $0.path != rel && MD.fold($0.name) == MD.fold(name) }
        var links: [LinkChange] = [], failed: [String] = []
        if !homonym { (links, failed) = rewriteLinks { Edit.unlink($0, name: name) } }
        // Solo se vuelven a leer la nota borrada y las que cambiaron sus enlaces.
        for r in [rel] + links.map(\.rel) { fileCache[r] = nil }
        if let t = trashed as URL? { push(.trash(rel: rel, trashed: t, links: links)) }
        if !failed.isEmpty { message = "La nota se movió, pero no se pudieron actualizar los enlaces en: \(failed.joined(separator: ", "))." }
        lastChange = Change(file: rel, undoable: trashed != nil)
        reload()
    }

    /// Reescribe las demás notas con `transform`. Devuelve el texto previo de las que cambió (para deshacer) y las que fallaron.
    func rewriteLinks(except skip: String? = nil, _ transform: (String) -> String) -> (changed: [LinkChange], failed: [String]) {
        var changed: [LinkChange] = []
        var failed: [String] = []
        for n in notes where n.path != skip {
            let u = url(n.path)
            guard let text = try? String(contentsOf: u, encoding: .utf8) else { continue }
            let updated = transform(text)
            guard updated != text else { continue }
            do { try updated.write(to: u, atomically: true, encoding: .utf8); changed.append((n.path, text, updated)) }
            catch { failed.append(n.path) }
        }
        return (changed, failed)
    }

    /// Renombra la nota y actualiza los enlaces [[...]] de las demás, los suyos a sí misma y las tarjetas de los lienzos.
    func renameNote(_ rel: String, to newName: String) -> String? {
        let clean = SafePath.name(newName)
        let dir = (rel as NSString).deletingLastPathComponent
        let newRel = (dir.isEmpty ? "" : dir + "/") + clean + ".md"
        let oldName = ((rel as NSString).lastPathComponent as NSString).deletingPathExtension
        guard !clean.isEmpty, clean != oldName else { return nil }
        // En un disco que no distingue mayúsculas, «nota» → «Nota» es el mismo archivo: no es un choque.
        let caseOnly = newRel.lowercased() == rel.lowercased()
        guard caseOnly || !FileManager.default.fileExists(atPath: url(newRel).path) else { message = "Ya existe una nota llamada \(clean)."; return nil }
        // Con otra nota del mismo nombre, `[[Nombre]]` puede ser de ella: solo se cambian los que de verdad traen aquí.
        let homonym = notes.contains { $0.path != rel && MD.fold($0.name) == MD.fold(oldName) }
        let bareIsMine = !homonym || resolve(oldName) == rel
        ensureBackup()
        do { try FileManager.default.moveItem(at: url(rel), to: url(newRel)) }
        catch { message = "No se pudo renombrar: \(error.localizedDescription)"; return nil }
        pinned = pinned.map { $0 == rel ? newRel : $0 }
        let rename: (String) -> String = { Edit.renameLinks($0, old: oldName, new: clean, folder: dir.isEmpty && !homonym ? nil : dir, bare: bareIsMine) }
        var (links, failed) = rewriteLinks(except: rel, rename)
        func rewrite(_ path: String, _ transform: (String) -> String?) {
            guard let text = readOptional(path), let updated = transform(text), updated != text else { return }
            do { try updated.write(to: url(path), atomically: true, encoding: .utf8); links.append((path, text, updated)) } catch { failed.append(path) }
        }
        rewrite(newRel, rename)   // los enlaces a sus propias secciones: `[[Nombre#Sección]]`
        for c in canvasFiles() { rewrite(c) { JSONCanvas.renameFile($0, from: rel, to: newRel) } }
        for r in [rel, newRel] + links.map(\.rel) { fileCache[r] = nil }
        push(.rename(old: rel, new: newRel, links: links))
        if !failed.isEmpty { message = "Se renombró, pero no se pudieron actualizar los enlaces en: \(failed.joined(separator: ", "))." }
        lastChange = Change(file: newRel, undoable: true)
        reload()
        return newRel
    }

    /// Guarda `text` junto a la nota como «Nombre (copia en conflicto AAAA-MM-DD HHmm).md», para no perderlo cuando
    /// no se puede guardar encima (la nota cambió fuera de la app). Sale en Avisos como copia en conflicto.
    @discardableResult
    func saveConflictCopy(_ rel: String, text: String) -> String? {
        let dir = (rel as NSString).deletingLastPathComponent
        let name = ((rel as NSString).lastPathComponent as NSString).deletingPathExtension
        let base = "\(name) (copia en conflicto \(Store.stamp("yyyy-MM-dd HHmm")))"
        var copy = (dir.isEmpty ? "" : dir + "/") + base + ".md"
        var n = 2
        while FileManager.default.fileExists(atPath: url(copy).path) { copy = (dir.isEmpty ? "" : dir + "/") + "\(base) \(n).md"; n += 1 }
        guard writeNote(copy, text: text) else { return nil }
        message = "«\(name)» cambió fuera de la app. Lo que escribiste quedó en «\((copy as NSString).lastPathComponent)»."
        return copy
    }

    func setProperty(_ rel: String, key: String, value: String, quiet: Bool = false) {
        edit(rel, quiet: quiet) { Edit.setFrontmatter($0, key: key, value: value) }
    }

    /// Marca o desmarca una casilla al leer una nota. Si es una tarea, como en cualquier lista: escribe la siguiente repetición,
    /// completa sus subtareas y pide el dato que falte. Las casillas que no son tareas (la compra) solo cambian.
    func toggleLine(_ rel: String, line: Int, raw: String? = nil) {
        if let raw, let task = tasks.filter({ $0.file == rel && $0.raw == raw }).min(by: { abs($0.line - line) < abs($1.line - line) }) {
            return setTask(task, done: !task.done)
        }
        edit(rel) { Edit.toggleCheckbox($0, line: line, expect: raw) }
    }

    /// Encabezado y celdas actuales de una fila de tabla, leídos del disco.
    func rowCells(file: String, line: Int) -> (header: [String], cells: [String])? {
        let lines = MD.lines(read(file))
        guard line >= 0, line < lines.count, MD.isTable(lines[line]) else { return nil }
        let h = MD.tableHeaderLine(lines, containing: line)
        return (MD.cells(lines[h]), MD.cells(lines[line]))
    }

    func tableHeader(file: String, headerLine: Int) -> [String] {
        let lines = MD.lines(read(file))
        return headerLine < lines.count ? MD.cells(lines[headerLine]) : []
    }

    func updateRow(file: String, line: Int, expectFirst: String, cells: [String]) {
        edit(file) { Edit.updateRow($0, line: line, expectFirst: expectFirst, cells: cells) }
    }

    func deleteRow(file: String, line: Int, expectFirst: String) {
        edit(file) { Edit.deleteRow($0, line: line, expectFirst: expectFirst) }
    }

    /// Con `header` (las columnas de la tabla), si la nota cambió y esa línea es ya de otra tabla, la fila va a la buena.
    func insertRow(file: String, afterLine: Int, cells: [String], header: [String]? = nil) {
        edit(file) { Edit.insertTableRow($0, afterLine: afterLine, cells: cells, header: header) }
    }

    func updateTask(_ t: TaskItem, text: String, due: Date?, priority: Int = -1, time: Int?? = nil, muted: Bool? = nil, duration: Int?? = nil) {
        edit(t.file) { Edit.updateTask($0, task: t, newText: text, due: due, priority: priority, time: time, muted: muted, duration: duration) }
    }

    func deleteTask(_ t: TaskItem) {
        edit(t.file) { Edit.deleteTask($0, task: t) }
    }

    /// Guarda los hábitos (nombre y criterio) en la revisión de esta semana, que la crea si falta. Las nuevas revisiones copian esa lista.
    func saveHabits(_ defs: [HabitDef]) {
        // Dos hábitos con el mismo nombre comparten marcas y no se distinguen: vale el primero.
        var seen = Set<String>()
        let defs = defs.filter { seen.insert(MD.fold($0.name)).inserted }
        let today = Date()
        let key = DayKey.weekKey(today)
        if reviews[key] == nil { createReview(key: key, monday: DayKey.weekStart(today)) }
        edit(reviewFile(key)) { Edit.setHabitTable($0, defs: defs) }
    }
}
