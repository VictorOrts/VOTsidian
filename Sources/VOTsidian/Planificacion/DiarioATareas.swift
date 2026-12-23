import Foundation

/// Líneas de la nota del día que se pueden pasar a tareas desde el Calendario. La tarea se queda en la misma línea de la nota, como
/// al convertirla en Notas: no hay copia en el Inbox.
enum DiaryTasks {
    struct Line: Identifiable, Equatable {
        var index: Int
        /// Lo escrito, sin viñeta ni la hora que pone la app al apuntar («- 10:30 …»).
        var text: String
        var id: Int { index }
    }

    /// Lo que se puede convertir: ni tareas (hechas o no), ni títulos, tablas, citas, código o líneas sin letras.
    static func candidates(_ body: String) -> [Line] {
        let lines = MD.lines(body), fence = MD.fenced(lines)
        return lines.indices.compactMap { i in
            guard !fence.contains(i), let text = split(lines[i])?.text else { return nil }
            return Line(index: i, text: text)
        }
    }

    /// `body` con esa línea convertida en tarea y el día que le toca, o `nil` si la línea ya no es la misma. Entiende fecha, hora y
    /// repetición. «Mañana» se cuenta desde el día de la nota; sin fecha, va a ese día, o a hoy si ya pasó: no nace vencida.
    static func convert(_ body: String, _ line: Line, day: Date, today: Date = DayKey.today()) -> (body: String, due: Date)? {
        var lines = MD.lines(body)
        guard lines.indices.contains(line.index), let s = split(lines[line.index]), s.text == line.text else { return nil }
        let p = NaturalDate.extractTask(s.text, today: day)
        let due = p.date ?? max(day, today)
        // Una línea que es solo una fecha («el viernes») se queda como título de la tarea.
        let title = p.text.contains(where: \.isLetter) ? p.text : s.text
        lines[line.index] = s.indent + Edit.taskLine(title, due: due, time: p.time, recurrence: p.recurrence, priority: p.priority, muted: p.muted, duration: p.duration)
        return (lines.joined(separator: "\n"), due)
    }

    private static func split(_ line: String) -> (indent: String, text: String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !MD.isTable(line), !trimmed.hasPrefix(">"), trimmed.firstMatch(of: /^#{1,6}\s/) == nil,
              line.firstMatch(of: /^\s*(?:[-*+]|[0-9]+[.)])\s+\[.\]/) == nil,
              let m = line.firstMatch(of: /^(\s*)(?:(?:[-*+]|[0-9]+[.)])\s+)?(.*)$/) else { return nil }
        let text = String(m.2).replacing(/^[0-9]{2}:[0-9]{2}\s+/, with: "").trimmingCharacters(in: .whitespaces)
        return text.contains(where: \.isLetter) ? (String(m.1), text) : nil
    }
}
