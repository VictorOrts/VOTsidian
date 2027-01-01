import AppKit
import Foundation

struct ReminderPlan: Equatable {
    var medicacion = true
    var medicacionMinutes = 9 * 60
    var review = true
    var reviewWeekday = 1 // 1 = domingo (Calendar gregoriano)
    var reviewMinutes = 19 * 60
    var monthlyWeight = true
    var weightMinutes = 9 * 60
    var tasks = true
    var mascota = true
    var birthdays = true
    var documents = true
    var events = true

    /// El plan guardado en Avisos (mismas claves y valores por defecto que `RemindersView`).
    static var stored: ReminderPlan {
        let d = UserDefaults.standard
        func flag(_ k: String) -> Bool { d.object(forKey: k) as? Bool ?? true }
        func int(_ k: String, _ v: Int) -> Int { d.object(forKey: k) as? Int ?? v }
        let plan = ReminderPlan(medicacion: flag("remMedicacion"), medicacionMinutes: int("remMedicacionMin", 540),
                            review: flag("remReview"), reviewWeekday: int("remReviewDay", 1), reviewMinutes: int("remReviewMin", 1140),
                            monthlyWeight: flag("remWeight"), weightMinutes: int("remWeightMin", 540),
                            tasks: flag("remTasks"), mascota: flag("remMascota"), birthdays: flag("remBirthdays"),
                            documents: flag("remDocs"), events: flag("remEvents"))
        return plan
    }
}

struct ReminderSources {
    var medicacion = MedicacionData()
    var tasks: [TaskItem] = []
    var mascota = MascotaData()
    var people: [Person] = []
    var documents: [(name: String, date: Date)] = []
    var events: [(name: String, date: Date)] = []
}

struct ICSEvent: Equatable, Identifiable {
    var uid: String
    var title: String
    var notes: String
    var start: Date
    var minutes: Int?   // nil = evento de día completo
    var rule: String?
    var extraTriggers: [String] = []
    /// Lo que dura el evento con hora, en minutos (`⏱` de la tarea); sin ella, 15 minutos.
    var duration: Int? = nil
    /// Qué resuelven los botones de su notificación; sin él, no lleva botones.
    var target: ReminderTarget? = nil
    /// La toma de hoy ya está marcada: su notificación de hoy sobra (en Calendar, el evento sigue).
    var doneToday = false
    var id: String { uid }
}

enum ICS {
    private static func fmtDate(_ d: Date) -> String { DayKey.string(d).replacingOccurrences(of: "-", with: "") }

    private static func fmtDateTime(_ d: Date, minutes: Int) -> String {
        String(format: "%@T%02d%02d00", fmtDate(d), minutes / 60, minutes % 60)
    }

    static func escape(_ s: String) -> String {
        // Un «\r» suelto también acaba la línea para algunos lectores: el resto del título pasaría por otro campo del evento.
        s.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).joined(separator: "\n").replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: "\n", with: "\\n")
    }

    static func stableID(_ s: String) -> String {
        var h: UInt64 = 5381
        for b in s.utf8 { h = (h &* 33) ^ UInt64(b) }
        return String(h, radix: 16)
    }

    static func events(_ src: ReminderSources, plan: ReminderPlan, today: Date = DayKey.today()) -> [ICSEvent] {
        let cal = DayKey.calendar()
        let medicacion = src.medicacion, tasks = src.tasks, mascota = src.mascota
        var out: [ICSEvent] = []

        // «UNTIL» lleva hora, como el inicio (lo pide el formato .ics), y es la última del día: el último día también se toma.
        // Un aviso por medicamento y hora: lo diario cada día; lo periódico cada N días desde la última toma.
        if plan.medicacion {
            for m in medicacion.active(on: today) where !m.asNeeded {
                let start: Date
                if m.every == 1 { start = max(today, m.start ?? today) }
                else if let next = medicacion.next(of: m) { start = max(next, today) }
                else { continue }
                let taken = medicacion.taken(m, on: today)
                let times = m.times.isEmpty ? [nil] : m.times.map(Medication.minutes)
                for (i, minutes) in times.enumerated() {
                    out.append(ICSEvent(uid: "med-\(ICS.stableID(MD.fold(m.name)))-\(i)",
                                        title: (m.isInjection ? "Pinchazo " : "Tomar ") + m.name + (m.dose.isEmpty ? "" : " (\(m.dose))"),
                                        notes: "Anótalo en \(VaultPath.medicacion). \(m.frequencyText).",
                                        start: start, minutes: minutes ?? plan.medicacionMinutes,
                                        rule: "FREQ=DAILY;INTERVAL=\(m.every)" + (m.end.map { ";UNTIL=\(fmtDate($0))T235959" } ?? ""),
                                        target: .medication(name: m.name, slot: i, injection: m.isInjection), doneToday: i < taken))
                }
            }
        }
        if plan.review {
            let weekday = min(max(plan.reviewWeekday, 1), 7)   // sale de las preferencias: puede ser cualquier cosa
            let delta = (weekday - cal.component(.weekday, from: today) + 7) % 7
            let codes = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
            out.append(ICSEvent(uid: "revision-semanal", title: "Repasar los hábitos",
                                notes: "Marca en VOTsidian los que falten de la semana.",
                                start: DayKey.adding(days: delta, to: today), minutes: plan.reviewMinutes,
                                rule: "FREQ=WEEKLY;BYDAY=\(codes[weekday - 1])"))
        }
        if plan.monthlyWeight {
            let first = cal.dateInterval(of: .month, for: today)!.start
            let end = DayKey.adding(days: -1, to: cal.date(byAdding: .month, value: 1, to: first)!)
            out.append(ICSEvent(uid: "peso-mensual", title: "Pesaje mensual",
                                notes: "En ayunas. Anótalo en \(VaultPath.peso).",
                                start: end, minutes: plan.weightMinutes, rule: "FREQ=MONTHLY;BYMONTHDAY=-1"))
        }
        if plan.tasks {
            for t in tasks where !t.done && !t.muted {   // 🔕: solo en la app
                guard let due = t.due, due >= today else { continue }
                // Con hora: evento a esa hora con aviso una hora antes. Las citas médicas avisan además el día anterior.
                let medical = t.file == VaultPath.medico
                out.append(ICSEvent(uid: "tarea-" + stableID(t.text + DayKey.string(due)), title: t.text,
                                    notes: medical ? "Cita en la nota \(t.noteName)." : "Tarea en la nota \(t.noteName).", start: due, minutes: t.time, rule: nil,
                                    extraTriggers: (medical ? ["-P1D"] : []) + (t.time != nil ? ["-PT1H"] : []), duration: t.duration,
                                    target: .task(file: t.file, text: t.text, due: due)))
            }
        }
        if plan.mascota {
            for u in mascota.upcoming {
                out.append(ICSEvent(uid: "mascota-" + stableID(u.title + DayKey.string(u.date)), title: "\(mascota.name): \(u.title)",
                                    notes: "Cita o revisión de \(mascota.name).", start: u.date, minutes: nil, rule: nil))
            }
        }
        if plan.birthdays {
            for p in src.people {
                guard let b = p.nextBirthday(from: today) else { continue }
                out.append(ICSEvent(uid: "cumple-" + stableID(p.name), title: "Cumpleaños de \(p.name)",
                                    notes: b.age.map { "Cumple \($0) años." } ?? "", start: b.date, minutes: nil, rule: "FREQ=YEARLY"))
            }
        }
        if plan.documents {
            for d in src.documents where d.date >= today {
                out.append(ICSEvent(uid: "doc-" + stableID(d.name + DayKey.string(d.date)), title: "Caduca: \(d.name)",
                                    notes: "Documento en la nota Documentos.", start: d.date, minutes: nil, rule: nil, extraTriggers: ["-P30D"]))
            }
        }
        if plan.events {
            for e in src.events where e.date >= today {
                out.append(ICSEvent(uid: "evento-" + stableID(e.name + DayKey.string(e.date)), title: e.name,
                                    notes: "Evento en VOTsidian.", start: e.date, minutes: nil, rule: nil, extraTriggers: ["-P7D"]))
            }
        }
        return out.sorted { $0.start < $1.start }
    }

    static func build(_ events: [ICSEvent]) -> String {
        var out = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//VOTsidian//ES", "CALSCALE:GREGORIAN"]
        let stamp = fmtDateTime(Date(), minutes: 0)
        for e in events {
            out += ["BEGIN:VEVENT", "UID:\(e.uid)@votsidian", "DTSTAMP:\(stamp)"]
            if let m = e.minutes { out += ["DTSTART:\(fmtDateTime(e.start, minutes: m))", "DURATION:PT\(e.duration ?? 15)M"] }
            else { out.append("DTSTART;VALUE=DATE:\(fmtDate(e.start))") }
            if let r = e.rule { out.append("RRULE:\(r)") }
            out += ["SUMMARY:\(escape(e.title))", "DESCRIPTION:\(escape(e.notes))",
                    "BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:\(escape(e.title))",
                    e.minutes == nil ? "TRIGGER:PT9H" : "TRIGGER:PT0S", "END:VALARM"]
            for t in e.extraTriggers { out += ["BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:\(escape(e.title))", "TRIGGER:\(t)", "END:VALARM"] }
            out.append("END:VEVENT")
        }
        out.append("END:VCALENDAR")
        return out.joined(separator: "\r\n") + "\r\n"
    }

    @MainActor
    static func openInCalendar(_ events: [ICSEvent]) -> Bool {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("VOTsidian") else { return false }
        let url = dir.appendingPathComponent("Avisos-VOTsidian.ics")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try build(events).write(to: url, atomically: true, encoding: .utf8)
        } catch { return false }
        return NSWorkspace.shared.open(url)
    }
}
