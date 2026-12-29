import Foundation

extension Store {
    /// Texto listo para pegar o enseñar en una consulta médica.
    func doctorSummary(today: Date = DayKey.today()) -> String {
        var l: [String] = []
        l.append("Resumen para consulta · \(DayKey.dmy(today))")
        l.append("")
        let w = weight
        if let last = w.last {
            l.append("PESO")
            l.append("- Actual: \(fmt(last.kg)) kg (\(DayKey.dmy(last.date)))")
            if let s = w.start { l.append("- Inicio: \(fmt(w.initialKg)) kg el \(DayKey.dmy(s)) → \(fmtDelta(last.kg - w.initialKg))") }
            if let left = w.remainingText { l.append("- Objetivo: \(fmt(w.goalKg, 0)) kg (\(left))") }
            if let r = w.ratePerMonth(window: 120) { l.append("- Ritmo de los últimos 4 meses: \(fmtDelta(r, unit: " kg/mes"))") }
            let recent = w.records.suffix(6).map { "\(DayKey.dmy($0.date)): \(fmt($0.kg))" }.joined(separator: " · ")
            l.append("- Últimos pesajes: \(recent)")
            l.append("")
        }
        let m = medicacion
        if !m.active().isEmpty {
            l.append("MEDICACIÓN")
            for med in m.active() {
                let last = m.last(of: med)
                var line = "- \(med.name)" + ([last?.dose ?? med.dose, med.form.lowercased()].filter { !$0.isEmpty }.map { " · \($0)" }.joined()) + " · \(med.frequencyText.lowercased())"
                if let last, !med.asNeeded { line += ". Última \(med.act): \(DayKey.dmy(last.date))" + (last.site.isEmpty ? "" : " (\(last.site))") }
                if let a = m.adherence(med) { line += ". Tomas completas \(a.done) de los últimos \(a.total) días" }
                l.append(line)
            }
            if let main = m.main, let first = m.doses.first {
                l.append("- \(main.name): \(plural(m.doses.count, main.act, main.act + "s")) desde \(DayKey.dmy(first.date))")
                for p in m.periods(weights: w.records) {
                    l.append("  - \(MD.formatNumber(p.mg, comma: true)) mg desde \(DayKey.dmy(p.start)): \(p.count) \(main.act)s" + (p.lostKg.map { ", \(fmt(abs($0))) kg \($0 < 0 ? "ganados" : "perdidos")" } ?? "") + (p.kgPerMonth.map { " (\(fmt($0)) kg/mes)" } ?? ""))
                }
            }
            l.append("")
        }
        let weeks = reviews.keys.sorted().suffix(4)
        if !weeks.isEmpty, !habitDefs.isEmpty {
            l.append("HÁBITOS (últimas \(weeks.count) semanas, días cumplidos de 7)")
            for h in habitDefs {
                let counts = weeks.compactMap { reviews[$0]?.habits.first { MD.fold($0.name) == MD.fold(h.name) }?.count }
                if !counts.isEmpty { l.append("- \(h.name): \(counts.map(String.init).joined(separator: ", "))") }
            }
            l.append("")
        }
        if plan.kcal > 0 { l.append("NUTRICIÓN: \(fmt(plan.kcal, 0)) kcal · proteína \(fmt(plan.protein, 0)) g · hidratos \(fmt(plan.carbs, 0)) g · grasas \(fmt(plan.fat, 0)) g"); l.append("") }
        let med = Parse.listItems(read(VaultPath.medico), section: "Tratamientos").map(\.text)
        if !med.isEmpty { l.append("OTROS TRATAMIENTOS"); med.forEach { l.append("- \($0)") }; l.append("") }
        if let t = Parse.tables(read(VaultPath.medico)).first(where: { MD.fold($0.title).contains("analisis") }), let r = t.rows.last {
            l.append("ÚLTIMO ANÁLISIS: " + r.cells.prefix(2).joined(separator: " · "))
            l.append("")
        }
        let next = tasks.filter { !$0.done && $0.file == VaultPath.medico && $0.due != nil }.sorted { $0.due! < $1.due! }
        if !next.isEmpty { l.append("PRÓXIMAS CITAS"); next.forEach { l.append("- \(DayKey.dmy($0.due!)): \($0.text)") } }
        return l.joined(separator: "\n")
    }
}
