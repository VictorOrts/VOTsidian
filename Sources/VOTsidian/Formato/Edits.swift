import Foundation

/// Transformaciones puras de texto Markdown. Cada una devuelve nil si no puede aplicarse.
enum Edit {
    /// Inserta `row` justo después de la última fila de tabla que cumple `match`.
    static func insertRow(_ text: String, row: String, after match: ([String]) -> Bool) -> String? {
        var lines = MD.lines(text)
        let rows = MD.tableRows(lines)
        // Sin ninguna fila aún (nota recién creada), va justo debajo de la cabecera de la primera tabla.
        let separator = rows.first { r in !r.cells.isEmpty && r.cells.allSatisfy { $0.range(of: #"^:?-+:?$"#, options: .regularExpression) != nil } }
        guard let last = rows.last(where: { match($0.cells) }) ?? separator else { return nil }
        lines.insertClamped(row, at: last.index + 1)
        return lines.joined(separator: "\n")
    }

    static func addWeight(_ text: String, date: Date, kg: Double, note: String) -> String? {
        let key = DayKey.dmy(date)
        let row = rowString([key, MD.formatNumber(kg), note])
        var lines = MD.lines(text)
        if let same = MD.tableRows(lines).first(where: { DayKey.dmyDate($0.cells[0]).map(DayKey.dmy) == key }) {
            // Corregir solo el peso (Inicio, ⌘K, Calendario) no borra la nota que ya tuviera ese día.
            // Tampoco las columnas que haya añadido el usuario.
            var cells = same.cells
            while cells.count < 3 { cells.append("") }
            cells[0] = key; cells[1] = MD.formatNumber(kg)
            if !note.isEmpty { cells[2] = note }
            lines[same.index] = rowString(cells)
            return lines.joined(separator: "\n")
        }
        return insertRow(text, row: row) { DayKey.dmyDate($0[0]) != nil }
    }

    /// Pinchazo en mg (un pinchazo por día y medicamento: el mismo día se corrige).
    static func addDose(_ text: String, date: Date, dose: Double, site: String, note: String, med: String = "") -> String? {
        addIntake(text, date: date, med: med, dose: "\(MD.formatNumber(dose, comma: true)) mg", site: site, note: note, replaceSameDay: true)
    }

    static func addMascotaVisit(_ text: String, date: Date, tipo: String, detalle: String, proxima: Date?, coste: String) -> String? {
        let row = rowString([DayKey.string(date), tipo, detalle, proxima.map(DayKey.string) ?? "", coste])
        return insertRow(text, row: row) { DayKey.date($0[0]) != nil }
    }

    static func toggleHabit(_ text: String, habit: String, day: Int) -> String? {
        var lines = MD.lines(text)
        guard let h = lines.firstIndex(where: { MD.fold($0).hasPrefix("| habito") }) else { return nil }
        var j = h + 2
        while j < lines.count, MD.isTable(lines[j]) {
            let c = MD.cells(lines[j])
            if MD.fold(c[0]) == MD.fold(habit), day >= 0, day + 1 < c.count {
                lines[j] = MD.setCell(lines[j], col: day + 1, value: c[day + 1].contains("✅") ? "" : "✅")
                return lines.joined(separator: "\n")
            }
            j += 1
        }
        return nil
    }

    /// Marca (o quita) todos los hábitos de un día de una vez.
    static func setAllHabits(_ text: String, day: Int, done: Bool) -> String? {
        var lines = MD.lines(text)
        guard (0..<7).contains(day), let h = lines.firstIndex(where: { MD.fold($0).hasPrefix("| habito") }) else { return nil }
        var changed = false
        var j = h + 2
        while j < lines.count, MD.isTable(lines[j]) {
            let c = MD.cells(lines[j])
            if !c[0].isEmpty, day + 1 < c.count, c[day + 1].contains("✅") != done {
                lines[j] = MD.setCell(lines[j], col: day + 1, value: done ? "✅" : "")
                changed = true
            }
            j += 1
        }
        return changed ? lines.joined(separator: "\n") : nil
    }

    static func setTask(_ text: String, task: TaskItem, done: Bool, on day: Date = Date()) -> String? {
        var lines = MD.lines(text)
        guard let i = MD.index(of: task.raw, in: lines, near: task.line), let l = marked(lines[i], done: done, on: day) else { return nil }
        lines[i] = l
        // Al completar una tarea se completan sus subtareas; al volver a abrirla, se quedan como estén.
        if done { for j in subtasks(lines, of: i) where isOpen(lines[j]) { lines[j] = marked(lines[j], done: true, on: day) ?? lines[j] } }
        return lines.joined(separator: "\n")
    }

    private static func isOpen(_ line: String) -> Bool { line.firstMatch(of: /^\s*(?:[-*+]|[0-9]+\.)\s+\[ \]/) != nil }

    /// Líneas de las subtareas de la tarea de la línea `i`: las casillas con más sangría, hasta la primera línea que no la tenga.
    static func subtasks(_ lines: [String], of i: Int) -> [Int] {
        guard lines.indices.contains(i), let base = MD.indent(lines[i]) else { return [] }
        let fence = MD.fenced(lines)
        var out: [Int] = []
        for j in (i + 1)..<max(lines.count, i + 1) {
            guard let n = MD.indent(lines[j]) else { continue }
            if n <= base { break }
            // Con texto, como en `Parse.tasks`: una casilla vacía no es una tarea.
            if !fence.contains(j), lines[j].firstMatch(of: /^\s*(?:[-*+]|[0-9]+\.)\s+\[[ xX]\]\s+\S/) != nil { out.append(j) }
        }
        return out
    }

    /// Última línea que cuelga de la de lista `i` (subtareas y texto con más sangría), o la propia `i`. Lo que se añade detrás de un
    /// elemento va después de ella: si no, sus subtareas pasaban a colgar de lo nuevo.
    static func lastHanging(_ lines: [String], from i: Int) -> Int {
        guard lines.indices.contains(i), let base = MD.indent(lines[i]) else { return i }
        var last = i
        for j in (i + 1)..<max(lines.count, i + 1) {
            guard let n = MD.indent(lines[j]) else { continue }
            if n <= base { break }
            last = j
        }
        return last
    }

    private static func marked(_ line: String, done: Bool, on day: Date) -> String? {
        var l = line
        guard let box = l.firstMatch(of: /^(\s*(?:[-*+]|[0-9]+\.)\s+\[)[ xX](\])/) else { return nil }
        l = String(box.1) + (done ? "x" : " ") + String(box.2) + l[box.range.upperBound...]
        if done {
            if !l.contains("[completion::"), l.range(of: #"✅\s*[0-9]{4}-[0-9]{2}-[0-9]{2}"#, options: .regularExpression) == nil { l += " [completion:: \(DayKey.string(day))]" }
        } else {
            l = l.replacingOccurrences(of: #"\s*(\[completion::[^\]]*\]|✅\s*[0-9]{4}-[0-9]{2}-[0-9]{2})"#, with: "", options: .regularExpression)
        }
        return l
    }

    /// Cuelga una subtarea de `task`, detrás de las que ya tenga y con su misma sangría.
    static func addSubtask(_ text: String, to task: TaskItem, line new: String) -> String? {
        var lines = MD.lines(text)
        guard let i = MD.index(of: task.raw, in: lines, near: task.line), let m = lines[i].firstMatch(of: /^(\s*)([-*+]|[0-9]+\.)\s/) else { return nil }
        let subs = subtasks(lines, of: i)
        let indent = subs.first.map { String(lines[$0].prefix { $0 == " " || $0 == "\t" }) } ?? String(m.1) + String(repeating: " ", count: m.2.count + 1)
        lines.insertClamped(indent + new, at: (subs.last ?? i) + 1)
        return lines.joined(separator: "\n")
    }

    /// Quita una tarea con sus subtareas: si se quedaran, pasarían a colgar de la tarea de encima.
    static func deleteTask(_ text: String, task: TaskItem) -> String? {
        var lines = MD.lines(text)
        guard let i = MD.index(of: task.raw, in: lines, near: task.line) else { return nil }
        for j in subtasks(lines, of: i).reversed() { lines.remove(at: j) }
        lines.remove(at: i)
        return lines.joined(separator: "\n")
    }

    /// Completa una tarea y, si se repite, escribe la siguiente.
    static func complete(_ text: String, task: TaskItem, done: Bool = true) -> String? {
        done && task.recurrence != nil ? completeRecurring(text, task: task) : setTask(text, task: task, done: done)
    }

    /// Añade una tarea a una nota cualquiera: en la casilla vacía de su plantilla, detrás de su última tarea o en «Tareas».
    static func addNoteTask(_ text: String, line new: String) -> String? {
        var lines = MD.lines(text)
        let fence = MD.fenced(lines)
        if let empty = lines.indices.first(where: { !fence.contains($0) && lines[$0].trimmingCharacters(in: .whitespaces) == "- [ ]" }) {
            lines[empty] = new
            return lines.joined(separator: "\n")
        }
        guard let last = Parse.tasks(text, file: "").last(where: { MD.indent($0.raw) == 0 })?.line else {
            return appendToSectionCreating(text, section: "Tareas", lines: [new])
        }
        lines.insertClamped(new, at: lastHanging(lines, from: last) + 1)
        return lines.joined(separator: "\n")
    }

    /// Una tarea como se escribe en la nota: `- [ ] Dentista ⏫ 📅 2026-11-02 ⏰ 17:30 ⏱ 1h 🔁 every week`. La hora solo va con fecha.
    static func taskLine(_ task: String, due: Date?, time: Int? = nil, recurrence: String? = nil, priority: Int = 0, muted: Bool = false, duration: Int? = nil) -> String {
        "- [ ] \(oneLine(task))" + priorityMark(priority) + dueMark(due, time) + durationMark(duration) + (muted ? " 🔕" : "") + (recurrence.map { " 🔁 every \($0)" } ?? "")
    }

    static func durationMark(_ minutes: Int?) -> String { minutes.map { " ⏱ \(TaskDuration.text($0))" } ?? "" }

    static func dueMark(_ due: Date?, _ time: Int?) -> String {
        guard let due else { return "" }
        return " 📅 \(DayKey.string(due))" + (time.map { " ⏰ \(TimeOfDay.text($0))" } ?? "")
    }

    static func addInboxTask(_ text: String, task: String, due: Date?, recurrence: String? = nil, priority: Int = 0, time: Int? = nil, muted: Bool = false, duration: Int? = nil) -> String? {
        var lines = MD.lines(text)
        let line = taskLine(task, due: due, time: time, recurrence: recurrence, priority: priority, muted: muted, duration: duration)
        guard let r = MD.section(lines, containing: "Pendiente de clasificar") else {
            lines.append(line)
            return lines.joined(separator: "\n")
        }
        let lastItem = r.last(where: { lines[$0].hasPrefix("- ") }).map { lastHanging(lines, from: $0) } ?? r.lowerBound - 1
        lines.insertClamped(line, at: lastItem + 1)
        return lines.joined(separator: "\n")
    }
}

extension Edit {
    /// Añade una fila a la tabla de la sección, tras la última fila con la primera celda rellena.
    static func addRow(_ text: String, section: String, cells: [String]) -> String? {
        var lines = MD.lines(text)
        guard let range = MD.section(lines, containing: section) else { return nil }
        let rows = MD.tableRows(lines).filter { range.contains($0.index) }
        guard rows.count >= 2 else { return nil }
        let after = rows.dropFirst(2).last(where: { !($0.cells.first ?? "").isEmpty })?.index ?? rows[1].index
        lines.insertClamped(rowString(cells), at: after + 1)
        return lines.joined(separator: "\n")
    }

    /// Cambia una celda de una fila de la sección. `expectFirst` evita editar la fila equivocada si el archivo cambió.
    static func setSectionCell(_ text: String, section: String, line: Int, expectFirst: String, column: String, value: String) -> String? {
        var lines = MD.lines(text)
        guard let range = MD.section(lines, containing: section), range.contains(line), line < lines.count, MD.isTable(lines[line]) else { return nil }
        let head = MD.tableRows(lines).first { range.contains($0.index) }
        guard let col = head?.cells.firstIndex(where: { MD.fold($0) == MD.fold(column) }) else { return nil }
        let cells = MD.cells(lines[line])
        guard cells.first == expectFirst, col < cells.count else { return nil }
        lines[line] = MD.setCell(lines[line], col: col, value: value)
        return lines.joined(separator: "\n")
    }
}

extension Edit {
    /// Completa una tarea que se repite: la marca hecha y añade justo debajo la siguiente repetición.
    static func completeRecurring(_ text: String, task: TaskItem, today: Date = DayKey.today()) -> String? {
        guard let base = task.recurrence, let done = setTask(text, task: task, done: true, on: today) else { return nil }
        let rule = Recurrence.pinningDay(base, due: task.due)
        var lines = MD.lines(done)
        // setTask no cambia el número de líneas: la tarea está en el mismo índice que en el texto original.
        guard let i = MD.index(of: task.raw, in: MD.lines(text), near: task.line), let next = Recurrence.next(after: task.due, rule: rule, today: today) else { return done }
        let prefix = task.raw.firstMatch(of: /^(\s*(?:[-*+]|[0-9]+\.)\s+\[)[ xX](\]\s+)/).map { String($0.1) + " " + String($0.2) } ?? "- [ ] "
        lines.insertClamped(prefix + task.text + priorityMark(task.priority) + dueMark(next, task.time) + durationMark(task.duration) + (task.muted ? " 🔕" : "") + " 🔁 every \(rule)", at: i + 1)
        // Con subtareas, la siguiente va detrás de ellas y se lleva una copia sin marcar: si no, se quedaría con las ya hechas.
        let subs = subtasks(MD.lines(done), of: i)
        if let last = subs.last {
            let parent = lines.remove(at: i + 1)
            let shift = task.due.map { DayKey.days(from: $0, to: next) } ?? 0
            lines.insertClamped(contentsOf: [parent] + subs.map { reopened(lines[$0], shift: shift) }, at: last + 1)
        }
        return lines.joined(separator: "\n")
    }
}

extension Edit {
    /// Una subtarea para la repetición siguiente: sin marcar y con sus fechas movidas los mismos días que la tarea.
    private static func reopened(_ line: String, shift: Int) -> String {
        guard let open = marked(line, done: false, on: DayKey.today()) else { return line }
        return open.replacing(/(📅|⏳)(\s*)([0-9]{4}-[0-9]{2}-[0-9]{2})/) { m in
            let day = DayKey.date(String(m.3)).map { DayKey.string(DayKey.adding(days: shift, to: $0)) } ?? String(m.3)
            return String(m.1) + String(m.2) + day
        }
    }
}

// MARK: - Edición genérica

extension Edit {
    /// El texto en una sola línea. Cualquier salto (también un «\r» suelto, de un texto pegado de Windows) partiría la fila de la
    /// tabla o la tarea en dos, y lo de después quedaría como texto suelto en la nota.
    static func oneLine(_ s: String) -> String {
        s.contains(where: \.isNewline) ? s.split(whereSeparator: \.isNewline).joined(separator: " ") : s
    }

    static func rowString(_ cells: [String]) -> String {
        "| " + cells.map { oneLine($0).replacingOccurrences(of: "|", with: "\\|") }.joined(separator: " | ") + " |"
    }

    static func updateRow(_ text: String, line: Int, expectFirst: String, cells: [String]) -> String? {
        var lines = MD.lines(text)
        guard line >= 0, line < lines.count, MD.isTable(lines[line]), MD.cells(lines[line]).first == expectFirst else { return nil }
        lines[line] = rowString(cells)
        return lines.joined(separator: "\n")
    }

    static func deleteRow(_ text: String, line: Int, expectFirst: String) -> String? {
        var lines = MD.lines(text)
        guard line >= 0, line < lines.count, MD.isTable(lines[line]), MD.cells(lines[line]).first == expectFirst else { return nil }
        lines.remove(at: line)
        return lines.joined(separator: "\n")
    }

    static func insertTableRow(_ text: String, afterLine hint: Int, cells: [String], header: [String]? = nil) -> String? {
        var lines = MD.lines(text)
        var afterLine = hint
        func headerCells(_ i: Int) -> [String]? { lines.indices.contains(i) && MD.isTable(lines[i]) ? MD.cells(lines[MD.tableHeaderLine(lines, containing: i)]) : nil }
        if let header, headerCells(hint) != header {
            // La nota cambió con la hoja abierta: se busca la tabla de esas columnas, la más cercana a donde estaba.
            let fence = MD.fenced(lines)
            guard let h = lines.indices.filter({ !fence.contains($0) && MD.isTable(lines[$0]) && MD.tableHeaderLine(lines, containing: $0) == $0 && MD.cells(lines[$0]) == header })
                .min(by: { abs($0 - hint) < abs($1 - hint) }) else { return nil }
            afterLine = h
            while afterLine + 1 < lines.count, MD.isTable(lines[afterLine + 1]) { afterLine += 1 }
        }
        guard afterLine >= 0, afterLine < lines.count, MD.isTable(lines[afterLine]) else { return nil }
        lines.insertClamped(rowString(cells), at: afterLine + 1)
        return lines.joined(separator: "\n")
    }

    /// Marca o desmarca la casilla `- [ ]` de una línea concreta.
    static func toggleCheckbox(_ text: String, line lineHint: Int, expect: String? = nil, on day: Date = Date(), completion: Bool = true) -> String? {
        var lines = MD.lines(text)
        // Si el archivo cambió desde que se pintó la pantalla, busca la línea exacta en vez de tocar otra.
        var line = lineHint
        if let expect, !(line >= 0 && line < lines.count && lines[line] == expect) {
            guard let found = MD.index(of: expect, in: lines, near: line) else { return nil }
            line = found
        }
        guard line >= 0, line < lines.count, let m = lines[line].firstMatch(of: /^(\s*(?:[-*+]|[0-9]+\.)\s+\[)([ xX])(\].*)$/) else { return nil }
        let wasDone = m.2 != " "
        var l = String(m.1) + (wasDone ? " " : "x") + String(m.3)
        if wasDone { l = l.replacingOccurrences(of: #"\s*(\[completion::[^\]]*\]|✅\s*[0-9]{4}-[0-9]{2}-[0-9]{2})"#, with: "", options: .regularExpression) }
        else if completion, !l.contains("[completion::") { l += " [completion:: \(DayKey.string(day))]" }
        lines[line] = l
        return lines.joined(separator: "\n")
    }

    static func priorityMark(_ p: Int) -> String { p == 3 ? " ⏫" : p == 2 ? " 🔼" : p == 1 ? " 🔽" : "" }

    /// `priority`: -1 la deja como está, 0 la quita, 1 a 3 la cambia. `time` y `duration`: `nil` las deja como están; `.some(nil)` las quita.
    /// `keepScheduled: false` quita también la fecha programada (⏳): sin ella, «quitar la fecha» dejaba la tarea en el mismo día.
    static func updateTask(_ text: String, task: TaskItem, newText: String, due: Date?, priority: Int = -1, time: Int?? = nil, muted: Bool? = nil, duration: Int?? = nil,
                           keepScheduled: Bool = true) -> String? {
        var lines = MD.lines(text)
        guard let i = MD.index(of: task.raw, in: lines, near: task.line), let m = lines[i].firstMatch(of: /^(\s*(?:[-*+]|[0-9]+\.)\s+\[[ xX]\]\s+)(.*)$/) else { return nil }
        let body = String(m.2)
        var tail = ""
        // Se conservan las demás fechas de Obsidian Tasks (programada, inicio, creada, hecha) y la marca de completada.
        for pattern in [#"⏳\s*[0-9]{4}-[0-9]{2}-[0-9]{2}"#, #"🛫\s*[0-9]{4}-[0-9]{2}-[0-9]{2}"#, #"➕\s*[0-9]{4}-[0-9]{2}-[0-9]{2}"#, #"✅\s*[0-9]{4}-[0-9]{2}-[0-9]{2}"#, #"\[completion::[^\]]*\]"#] where keepScheduled || !pattern.hasPrefix("⏳") {
            if let r = body.range(of: pattern, options: .regularExpression) { tail += " " + body[r] }
        }
        if let r = Recurrence.find(in: body) { tail = " " + r.trimmingCharacters(in: .whitespaces) + tail }
        let prio = priority < 0 ? task.priority : priority
        lines[i] = String(m.1) + oneLine(newText).trimmingCharacters(in: .whitespaces) + priorityMark(prio) + dueMark(due, time ?? task.time) + durationMark(duration ?? task.duration) + ((muted ?? task.muted) ? " 🔕" : "") + tail
        return lines.joined(separator: "\n")
    }

    static func deleteLine(_ text: String, raw: String, hint: Int) -> String? {
        var lines = MD.lines(text)
        guard let i = MD.index(of: raw, in: lines, near: hint) else { return nil }
        lines.remove(at: i)
        return lines.joined(separator: "\n")
    }

    static func setFrontmatter(_ text: String, key: String, value: String) -> String? {
        var lines = MD.lines(text)
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") else { return nil }
        if let i = lines[1..<end].firstIndex(where: { $0.hasPrefix("\(key):") }) {
            let old = String(lines[i].dropFirst(key.count + 1)).trimmingCharacters(in: .whitespaces)
            let quoted = old.hasPrefix("\"") || yamlNeedsQuotes(value)
            lines[i] = "\(key):" + (value.isEmpty ? "" : quoted ? " " + yamlQuoted(value) : " \(value)")
        } else {
            lines.insertClamped("\(key):" + (value.isEmpty ? "" : yamlNeedsQuotes(value) ? " " + yamlQuoted(value) : " \(value)"), at: end)
        }
        return lines.joined(separator: "\n")
    }

    /// Valores que YAML leería mal sin comillas: con «: » o « #», que empiezan por un signo especial (`[[enlace]]`, `@`, `#`…) o con espacios en los bordes.
    static func yamlNeedsQuotes(_ v: String) -> Bool {
        guard let first = v.first else { return false }
        // `[a, b]` y `{a: 1}` son listas y mapas de YAML escritos a propósito; `[[Nota]]` no, es un enlace.
        if !v.hasPrefix("[["), (v.hasPrefix("[") && v.hasSuffix("]")) || (v.hasPrefix("{") && v.hasSuffix("}")) { return false }
        return v.contains(": ") || v.contains(" #") || v.hasSuffix(":") || v.hasPrefix("- ") || v.hasPrefix("? ")
            || "[]{}&*!|>'\"%@`#,".contains(first) || v != v.trimmingCharacters(in: .whitespaces)
    }

    static func yamlQuoted(_ v: String) -> String {
        "\"" + v.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    static func setFrontmatterList(_ text: String, key: String, items: [String]) -> String? {
        var lines = MD.lines(text)
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") else { return nil }
        let new = ["\(key):"] + items.map { "  - \($0)" }
        if let i = lines[1..<end].firstIndex(where: { $0.hasPrefix("\(key):") }) {
            var j = i + 1
            while j < end, lines[j].trimmingCharacters(in: .whitespaces).hasPrefix("- ") { j += 1 }
            lines.replaceSubrange(i..<j, with: new)
        } else {
            lines.insertClamped(contentsOf: new, at: end)
        }
        return lines.joined(separator: "\n")
    }

    /// Cambia los enlaces a `old` por `new`. Entiende mayúsculas y tildes distintas (`[[medico]]` → «Médico») y enlaces
    /// con carpeta (`[[Salud/Médico]]`), que conservan su carpeta; los de otra carpeta con el mismo nombre no se tocan (con
    /// `folder` a `nil` valen todas). `bare: false` deja los que van sin carpeta, que son de otra nota con el mismo nombre.
    static func renameLinks(_ text: String, old: String, new: String, folder: String? = nil, bare: Bool = true) -> String {
        guard let re = try? NSRegularExpression(pattern: #"\[\[([^\]|#\\]+)(?=[\]|#\\])"#) else { return text }
        let ns = text as NSString
        let oldKey = MD.fold(old), folderKey = folder.map { "/" + MD.fold($0) }
        var out = text
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed() {
            let target = ns.substring(with: m.range(at: 1))
            let dir = (target as NSString).deletingLastPathComponent
            guard MD.fold((target as NSString).lastPathComponent) == oldKey else { continue }
            if dir.isEmpty { if !bare { continue } } else if let folderKey, !folderKey.hasSuffix("/" + MD.fold(dir)) { continue }
            let replacement = dir.isEmpty ? new : dir + "/" + new
            out = (out as NSString).replacingCharacters(in: m.range(at: 1), with: replacement)
        }
        return out
    }

}

extension Edit {
    /// Añade una línea de lista a una sección. Si hay un punto vacío (`- `), lo rellena.
    static func appendToSection(_ text: String, section: String, line: String) -> String? {
        var lines = MD.lines(text)
        guard let r = MD.section(lines, containing: section) else { return nil }
        if let empty = r.first(where: { ["-", "- [ ]"].contains(lines[$0].trimmingCharacters(in: .whitespaces)) }) {
            lines[empty] = line
        } else {
            let last = r.last(where: { lines[$0].hasPrefix("- ") }).map { lastHanging(lines, from: $0) } ?? (r.lowerBound - 1)
            lines.insertClamped(line, at: last + 1)
        }
        return lines.joined(separator: "\n")
    }
}

extension Edit {
    /// Reescribe la tabla de hábitos con la lista dada (nombre y criterio), conservando las marcas de cada día.
    static func setHabitTable(_ text: String, defs: [HabitDef]) -> String? {
        var lines = MD.lines(text)
        guard let h = lines.firstIndex(where: { MD.fold($0).hasPrefix("| habito") }) else { return nil }
        var end = h + 1
        while end < lines.count, MD.isTable(lines[end]) { end += 1 }
        var old: [String: [String]] = [:]
        for j in (h + 2)..<max(end, h + 2) {
            let c = MD.cells(lines[j])
            old[MD.fold(c[0])] = (1...7).map { $0 < c.count ? c[$0] : "" }
        }
        var block = ["| Hábito | L | M | X | J | V | S | D | Criterio |", "| :----- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :------- |"]
        for d in defs {
            let marks = old[MD.fold(d.name)] ?? [String](repeating: "", count: 7)
            block.append(rowString([d.name] + marks + [d.criterion]))
        }
        lines.replaceSubrange(h..<end, with: block)
        return lines.joined(separator: "\n")
    }

    /// Convierte los enlaces a una nota en texto (para cuando la nota se elimina). Quita el separador " · " que lo rodeaba.
    /// Como `renameLinks`, entiende mayúsculas y tildes distintas (`[[medico]]`) y enlaces con carpeta (`[[Salud/Médico]]`).
    static func unlink(_ text: String, name: String) -> String {
        guard let re = try? NSRegularExpression(pattern: #"\[\[([^\]|#\\]+)(?:#[^\]|\\]*)?(?:\\?\|([^\]]*))?\]\]"#),
              let sep = try? NSRegularExpression(pattern: #"^[ \t]·[ \t]$"#) else { return text }
        let key = MD.fold(name)
        var out = text as NSString
        func isSeparator(_ r: NSRange) -> Bool {
            r.location >= 0 && r.location + r.length <= out.length && sep.firstMatch(in: out.substring(with: r), range: NSRange(location: 0, length: 3)) != nil
        }
        for m in re.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)).reversed() {
            let target = (text as NSString).substring(with: m.range(at: 1))
            guard MD.fold((target as NSString).lastPathComponent) == key else { continue }
            let before = NSRange(location: m.range.location - 3, length: 3), after = NSRange(location: m.range.location + m.range.length, length: 3)
            if isSeparator(before) {
                out = out.replacingCharacters(in: NSRange(location: before.location, length: 3 + m.range.length), with: "") as NSString
            } else if isSeparator(after) {
                out = out.replacingCharacters(in: NSRange(location: m.range.location, length: m.range.length + 3), with: "") as NSString
            } else {
                let alias = m.range(at: 2).location != NSNotFound ? (text as NSString).substring(with: m.range(at: 2)) : (target as NSString).lastPathComponent
                out = out.replacingCharacters(in: m.range, with: alias) as NSString
            }
        }
        return out as String
    }
}


extension Edit {
    /// Añade enlaces a una línea final «Relacionado» (o a la línea de enlaces del pie). No repite los que la nota ya tiene.
    static func addRelated(_ text: String, links: [String]) -> String? {
        var lines = MD.lines(text)
        while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        let existing = Set(Links.extract(text).map { MD.fold($0) })
        let new = links.filter { !existing.contains(MD.fold($0)) }
        guard !new.isEmpty else { return text }
        let tokens = new.map { "[[\($0)]]" }.joined(separator: " · ")
        if let last = lines.last, last.hasPrefix("Relacionado:") || last.range(of: #"^(\[\[[^\]]+\]\](?: · )?)+$"#, options: .regularExpression) != nil {
            lines[lines.count - 1] = last + " · " + tokens
        } else if lines.last == "---" {
            lines.append("Relacionado: " + tokens)
        } else {
            lines += ["", "---", "Relacionado: " + tokens]
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

extension Edit {
    /// Enlaces `[[..]]`, código `..`, direcciones y paréntesis: ahí no se enlaza. Se compilan una vez.
    private static let protectedZones = [#"\[\[[^\]]*\]\]"#, #"`[^`]*`"#, #"https?://\S+"#, #"\([^)]*\)"#].compactMap { try? NSRegularExpression(pattern: $0) }

    /// Convierte la primera mención sin enlazar de `name` en `[[name]]` (fuera de código, enlaces y direcciones).
    static func linkMention(_ text: String, name: String) -> String? {
        guard name.count >= 3 else { return nil }
        var lines = MD.lines(text)
        let fence = MD.fenced(lines)
        var start = 0
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") { start = end + 1 }
        let pattern = "(?<![\\p{L}\\p{N}\\[|/#.])" + NSRegularExpression.escapedPattern(for: name) + "(?![\\p{L}\\p{N}\\]|/])"
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        for i in start..<lines.count where !fence.contains(i) {
            let line = lines[i]
            let ns = line as NSString
            let matches = re.matches(in: line, range: NSRange(location: 0, length: ns.length))
            if matches.isEmpty { continue }
            // zonas protegidas: enlaces [[..]], código `..` y direcciones
            let protected = protectedZones.flatMap { $0.matches(in: line, range: NSRange(location: 0, length: ns.length)).map(\.range) }
            for m in matches {
                if protected.contains(where: { NSIntersectionRange($0, m.range).length > 0 }) { continue }
                let found = ns.substring(with: m.range)
                let link = found == name ? "[[\(name)]]" : "[[\(name)|\(found)]]"
                lines[i] = ns.replacingCharacters(in: m.range, with: link)
                return lines.joined(separator: "\n")
            }
        }
        return nil
    }
}

extension Edit {
    /// Añade líneas a una sección; si la sección no existe la crea antes del pie de la nota.
    static func appendToSectionCreating(_ text: String, section: String, lines new: [String]) -> String? {
        guard !new.isEmpty else { return nil }
        var lines = MD.lines(text)
        if let r = MD.section(lines, containing: section) {
            var last = r.last(where: { !lines[$0].trimmingCharacters(in: .whitespaces).isEmpty && lines[$0] != "---" }) ?? (r.lowerBound - 1)
            if last < r.lowerBound - 1 { last = r.lowerBound - 1 }
            lines.insertClamped(contentsOf: new, at: last + 1)
        } else {
            var at = lines.count
            while at > 0, lines[at - 1].trimmingCharacters(in: .whitespaces).isEmpty { at -= 1 }
            if let hr = lines.lastIndex(of: "---"), hr > 0, hr >= at - 3 { at = hr }
            let gap = at > 0 && !lines[at - 1].trimmingCharacters(in: .whitespaces).isEmpty ? [""] : []
            lines.insertClamped(contentsOf: gap + ["## \(section)"] + new + [""], at: at)
        }
        return lines.joined(separator: "\n")
    }
}
