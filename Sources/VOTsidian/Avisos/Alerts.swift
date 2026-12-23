import Foundation

struct Alert: Identifiable, Equatable {
    enum Level: Int { case urgent = 0, soon = 1, info = 2 }
    /// Lo que se puede resolver desde el propio aviso, sin ir a la pantalla.
    enum Action: Equatable {
        case injectToday
        /// Marca como hecha hoy la toma de un medicamento (por nombre).
        case take(String)

        var title: String {
            switch self {
            case .take: "Tomada"
            case .injectToday: "Me pinché hoy"
            }
        }
    }
    var level: Level
    var icon: String
    var text: String
    var screen: Screen
    var action: Action? = nil
    /// Estable entre recálculos: SwiftUI no vuelve a pintar la lista entera cada vez que se piden los avisos.
    var id: String { "\(screen.rawValue)|\(text)" }
}

extension Store {
    /// Cosas que piden atención, de más a menos urgente.
    /// Lo mismo que `computeAlerts`, guardado hasta que cambie algo que lo afecte: la barra lateral, Inicio, Avisos y la barra de
    /// menús lo piden en cada cambio, y entre dos cambios de las notas el resultado es el mismo.
    func alerts(today: Date = DayKey.today()) -> [Alert] {
        let backupReady = dailyBackupDay == nil || backupJob.wait(timeout: .now()) == .success
        let key = "\(revision)|\(DayKey.string(today))|\(hiddenModules.map(\.rawValue).sorted())|\(backupFailure ?? "")|\(dailyBackupDay ?? "")|\(backupReady)|\(daysSinceLastBackup(today: today) ?? -1)"
        if let c = alertsCache, c.key == key { return c.alerts }
        let result = computeAlerts(today: today)
        alertsCache = (key, result)
        return result
    }

    /// Cosas que piden atención, de más a menos urgente.
    func computeAlerts(today: Date = DayKey.today()) -> [Alert] {
        var out: [Alert] = []

        // Lo periódico avisa antes y al ir tarde; lo diario, si hoy falta alguna toma.
        let main = medicacion.main
        for m in medicacion.active(on: today) where !m.asNeeded && m.every > 1 {
            guard let d = medicacion.daysUntil(m, today: today), medicacion.taken(m, on: today) == 0 else { continue }
            let action: Alert.Action = m == main ? .injectToday : .take(m.name)
            let act = m.isInjection ? "Pinchazo" : "Toma"
            if d < 0 { out.append(Alert(level: .urgent, icon: m.icon, text: "\(act) de \(m.name) con \(-d) \(-d == 1 ? "día" : "días") de retraso", screen: .medicacion, action: action)) }
            else if d == 0 { out.append(Alert(level: .urgent, icon: m.icon, text: "Hoy toca \(m.isInjection ? "el pinchazo" : "la toma") de \(m.name)", screen: .medicacion, action: action)) }
            else if d <= 2 { out.append(Alert(level: .soon, icon: m.icon, text: "\(act) de \(m.name) \(relativeDays(d))", screen: .medicacion)) }
        }
        let daily = medicacion.pending(today: today).filter { $0.med.every == 1 }
        if daily.count == 1, let p = daily.first {
            out.append(Alert(level: .info, icon: p.med.icon, text: "Hoy falta tomar \(p.med.name)" + (p.left > 1 ? " (\(p.left) tomas)" : ""), screen: .medicacion, action: .take(p.med.name)))
        } else if daily.count > 1 {
            out.append(Alert(level: .info, icon: "pills", text: "Hoy falta tomar: \(daily.map(\.med.name).joined(separator: ", "))", screen: .medicacion))
        }
        if let l = weight.last {
            let days = DayKey.days(from: l.date, to: today)
            if days > 31 { out.append(Alert(level: .soon, icon: "scalemass", text: "Hace \(days) días que no registras el peso", screen: .peso)) }
        }
        let overdue = tasks.filter { !$0.done && ($0.due.map { $0 < today } ?? false) }
        if !overdue.isEmpty { out.append(Alert(level: .urgent, icon: "checklist", text: "\(overdue.count) \(overdue.count == 1 ? "tarea vencida" : "tareas vencidas")", screen: .tareas)) }
        let dueToday = tasks.filter { !$0.done && $0.due == today }
        if !dueToday.isEmpty { out.append(Alert(level: .soon, icon: "checklist", text: "\(dueToday.count) \(dueToday.count == 1 ? "tarea" : "tareas") para hoy", screen: .tareas)) }

        for t in tasks where !t.done && t.file == VaultPath.medico {
            guard let due = t.due else { continue }
            let n = DayKey.days(from: today, to: due)
            if n >= 0, n <= 7 { out.append(Alert(level: n <= 1 ? .urgent : .soon, icon: "cross.case", text: "\(t.text) \(relativeDays(n))" + (t.time.map { " a las \(TimeOfDay.text($0))" } ?? ""), screen: .salud)) }
        }
        for d in documents {
            let n = DayKey.days(from: today, to: d.date)
            if n < 0 { out.append(Alert(level: .urgent, icon: "doc.on.doc", text: "\(d.name) caducó el \(DayKey.dmy(d.date))", screen: .documentos)) }
            else if n <= 30 { out.append(Alert(level: .soon, icon: "doc.on.doc", text: "\(d.name) caduca \(relativeDays(n))", screen: .documentos)) }
        }
        out += rentaAlerts(today: today)
        for p in people {
            if let b = p.nextBirthday(from: today) {
                let n = DayKey.days(from: today, to: b.date)
                if n <= 7 { out.append(Alert(level: n == 0 ? .urgent : .info, icon: "gift", text: "Cumpleaños de \(p.name) \(relativeDays(n))" + (b.age.map { " (\($0) años)" } ?? ""), screen: .personas)) }
            }
        }
        for o in mascota.overdue { out.append(Alert(level: .soon, icon: "pawprint", text: "\(mascota.name): \(o.title) vencida el \(DayKey.dmy(o.date))", screen: .mascota)) }
        for u in mascota.upcoming.prefix(2) {
            let n = DayKey.days(from: today, to: u.date)
            if n <= 14 { out.append(Alert(level: .info, icon: "pawprint", text: "\(mascota.name): \(u.title) \(relativeDays(n))", screen: .mascota)) }
        }
        for e in events {
            let n = DayKey.days(from: today, to: e.date)
            if n >= 0, n <= 14, noteMeta[e.path]?["estado"] != "pagado" {
                out.append(Alert(level: .info, icon: "party.popper", text: "\(e.name) \(relativeDays(n))", screen: .calendario))
            }
        }
        // Solo en la app (la que hace copias al abrir): un fallo de hoy o una copia demasiado vieja.
        if let f = backupFailure {
            out.append(Alert(level: .urgent, icon: "externaldrive.badge.exclamationmark", text: f, screen: .ajustes))
        } else if dailyBackupDay != nil, backupJob.wait(timeout: .now()) == .success, let days = daysSinceLastBackup(today: today), days > 2 {
            out.append(Alert(level: .soon, icon: "externaldrive.badge.exclamationmark", text: "La última copia de seguridad es de hace \(days) días", screen: .ajustes))
        }
        if !pendingDownloads.isEmpty { out.append(Alert(level: .soon, icon: "icloud.and.arrow.down", text: "\(pendingDownloads.count) archivos de iCloud sin descargar en este Mac (no entran en las copias)", screen: .ajustes)) }
        if !unreadableFiles.isEmpty { out.append(Alert(level: .soon, icon: "exclamationmark.triangle", text: "\(unreadableFiles.count) \(unreadableFiles.count == 1 ? "nota no se puede leer" : "notas no se pueden leer"): \(unreadableFiles.prefix(2).joined(separator: ", "))", screen: .ajustes)) }
        let conflicts = conflictCopies
        if !conflicts.isEmpty {
            out.append(Alert(level: .soon, icon: "exclamationmark.triangle", text: "\(conflicts.count) \(conflicts.count == 1 ? "posible copia en conflicto" : "posibles copias en conflicto") de iCloud: \(conflicts.prefix(2).map(\.name).joined(separator: ", "))", screen: .notas))
        }
        let wk = DayKey.weekKey(today)
        let weekday = Calendar(identifier: .iso8601).component(.weekday, from: today)
        if let r = reviews[wk], r.totalDone == 0, weekday == 1 || weekday >= 5 {
            out.append(Alert(level: .info, icon: "calendar.badge.checkmark", text: "Sin hábitos marcados en la semana \(wk.suffix(2))", screen: .semana))
        }
        // Dos avisos iguales (mismo texto y pantalla) son uno: además comparten id. Los de módulos ocultos no salen.
        var seen = Set<String>()
        return out.filter { isVisible($0.screen) && seen.insert($0.id).inserted }.sorted { $0.level.rawValue < $1.level.rawValue }
    }
}

extension Store {
    /// Notas que iCloud duplicó al detectar dos versiones: «Nota 2.md» junto a «Nota.md» (o «… copia en conflicto»).
    var conflictCopies: [NoteFile] {
        let existing = Set(notes.map(\.path))
        return notes.filter { Store.isConflictCopy($0.path, existing: existing) }
    }

    static func isConflictCopy(_ path: String, existing: Set<String>) -> Bool {
        let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        let dir = (path as NSString).deletingLastPathComponent
        func sibling(_ n: String) -> String { (dir.isEmpty ? "" : dir + "/") + n + ".md" }
        let folded = MD.fold(name)
        if folded.contains("conflicted copy") || folded.contains("copia en conflicto") { return true }
        guard let space = name.lastIndex(of: " "), let n = Int(name[name.index(after: space)...]), n >= 2 else { return false }
        return existing.contains(sibling(String(name[..<space])))
    }
}

extension Store {
    /// Números de la barra lateral. Se calculan una vez por recarga, no en cada pintado.
    func sidebarCounts(today: Date = DayKey.today()) -> [Screen: Int] {
        var out: [Screen: Int] = [:]
        out[.tareas] = tasks.filter { !$0.done && ($0.due.map { $0 <= today } ?? false) }.count
        out[.compra] = shoppingItems.filter { !$0.done }.count
        out[.avisos] = alerts(today: today).filter { $0.level != .info }.count
        out[.enlaces] = brokenLinkCount
        if let d = medicacion.daysUntilNext, d <= 0 { out[.medicacion] = 1 }
        return out.filter { $0.value > 0 }
    }

    /// Cuántos enlaces no llevan a nada. Versión barata de `brokenLinks()`: usa los enlaces ya analizados y no busca sugerencias.
    var brokenLinkCount: Int {
        if let c = brokenCountCache, c.revision == revision { return c.count }
        let n = countBrokenLinks()
        brokenCountCache = (revision, n)
        return n
    }

    private func countBrokenLinks() -> Int {
        var n = 0
        for note in notes {
            let names = fileCache[note.path]?.parsed.links ?? Links.extract(noteTexts[note.path] ?? "")
            n += Set(names).filter { resolve($0) == nil && attachmentURL($0) == nil && screenAlias($0) == nil }.count
        }
        return n
    }
}

extension Store {
    /// Hace lo que propone un aviso. Devuelve `false` si ya no se puede (la nota cambió).
    @discardableResult
    func perform(_ action: Alert.Action) -> Bool {
        switch action {
        case .injectToday: injectToday()
        case .take(let name):
            guard let m = medicacion.meds.first(where: { $0.name == name }) else { return false }
            take(m)
        }
        return true
    }
}
