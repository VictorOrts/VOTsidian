import Charts
import SwiftUI

/// El mes en cifras, sacado de lo que ya se apunta en otras pantallas: aquí no se rellena nada.
struct MesView: View {
    @Environment(Store.self) private var store
    @State private var offset = 0

    private var cal: Calendar { DayKey.calendar() }
    private var start: Date { cal.date(byAdding: .month, value: offset, to: cal.dateInterval(of: .month, for: DayKey.today())!.start)! }
    private var end: Date { DayKey.adding(days: -1, to: cal.date(byAdding: .month, value: 1, to: start)!) }
    private var key: String { String(DayKey.string(start).prefix(7)) }

    private func monthName(_ d: Date) -> String { DayKey.esLong(d, .dateTime.month(.wide)) }

    var body: some View {
        let _ = BodyCounter.hit("MesView")
        let now = store.monthStats(from: start, to: end)
        // El mes en curso se compara con los mismos días del anterior: contra un mes entero saldría siempre peor.
        let previousStart = cal.date(byAdding: .month, value: -1, to: start)!, previousEnd = DayKey.adding(days: -1, to: start)
        let cut = offset == 0 ? min(previousEnd, DayKey.adding(days: DayKey.days(from: start, to: store.today), to: previousStart)) : previousEnd
        let before = store.monthStats(from: previousStart, to: cut)
        let weekKeys = store.reviews.keys.sorted().filter { DayKey.monday(ofWeek: $0).map { $0 >= start && $0 <= end } ?? false }
        let weekPct: [(String, Double)] = weekKeys.compactMap { k in
            store.reviews[k]?.rate(today: DayKey.today()).map { ("S" + k.suffix(2), $0 * 100) }
        }

        ScrollView {
            // Perezoso: lo de abajo no se construye hasta que se ve.
            LazyVStack(alignment: .leading, spacing: 18) {
                HStack {
                    Button { offset -= 1 } label: { Image(systemName: "chevron.left").accessibilityLabel("Anterior") }
                    Text(capitalizedFirst(DayKey.esLong(start, .dateTime.month(.wide).year()))).font(.title3.weight(.semibold)).frame(minWidth: 180)
                    Button { offset += 1 } label: { Image(systemName: "chevron.right").accessibilityLabel("Siguiente / abrir") }.disabled(offset >= 0)
                    if offset != 0 { Button("Este mes") { offset = 0 } }
                }

                TileRow {
                    Tile(title: "Peso", value: fmtDelta(now.weightDelta),
                         note: now.weight.map { "ahora \(fmt($0, unit: " kg"))" + (now.weighings == 0 ? "" : " · \(plural(now.weighings, "pesaje", "pesajes"))") } ?? "sin pesaje este mes",
                         tint: (now.weightDelta ?? 0) < 0 ? Brand.accent : nil)
                    Tile(title: "Pinchazos", value: "\(now.doses)", note: now.lastDose.map { "dosis \($0)" })
                    Tile(title: "Hábitos", value: now.habits.map(percentText) ?? "–", note: offset == 0 ? "hasta hoy" : "de todo el mes")
                    Tile(title: "Tareas hechas", value: "\(now.done)")
                }

                MonthComparison(now: now, before: before, name: monthName(start), previousName: monthName(previousStart),
                                until: cut < previousEnd ? cal.component(.day, from: cut) : nil)

                let sleeps = store.diarySeries("sueno_h", from: start, to: end)
                if !sleeps.isEmpty {
                    Card(title: "Sueño", icon: "moon.zzz", info: "Se anota con «dormí 7,5» en ⌘K y se guarda en la nota del día (sueno_h).") {
                        Tile(title: "Sueño medio", value: fmt(sleeps.reduce(0) { $0 + $1.1 } / Double(sleeps.count), unit: " h"), note: plural(sleeps.count, "día anotado", "días anotados"))
                        if sleeps.count > 2 {
                            Chart(sleeps, id: \.0) { m in
                                BarMark(x: .value("Día", m.0, unit: .day), y: .value("Horas", m.1)).foregroundStyle(m.1 >= 7 ? Brand.accent : m.1 < 6 ? Brand.bad : Brand.warn).cornerRadius(3)
                            }
                            .frame(height: 110)
                        }
                    }
                }
                if weekPct.count > 1 {
                    Card(title: "Hábitos por semana", icon: "chart.bar") {
                        Chart(weekPct, id: \.0) { w in
                            BarMark(x: .value("Semana", w.0), y: .value("%", w.1)).foregroundStyle(Brand.accent.gradient).cornerRadius(4)
                                .annotation(position: .top) { Text("\(Int(w.1))").font(.caption2).foregroundStyle(.secondary) }
                        }
                        .chartYScale(domain: 0...110).chartYAxis(.hidden).frame(height: 130)
                    }
                }

            }
            .padding(24)
            .readableWidth()
        }
        .navigationTitle("Resumen del mes")
    }
}

/// Las cifras de unos días, para enseñarlas y para compararlas con otros.
struct MonthStats: Equatable {
    /// Cambio de peso, contado desde el último pesaje anterior (o el primero de esos días).
    var weightDelta: Double?
    var weight: Double?
    var weighings = 0
    var doses = 0
    var lastDose: String?
    /// Cumplimiento de 0 a 1.
    var habits: Double?
    var done = 0
    var sleep: Double?
}

extension Store {
    func monthStats(from start: Date, to end: Date) -> MonthStats {
        var s = MonthStats()
        let inside = { (d: Date) in d >= start && d <= end }
        let weights = weight.records.filter { inside($0.date) }
        s.weighings = weights.count
        s.weight = weights.last?.kg
        if let from = weight.records.last(where: { $0.date < start })?.kg ?? weights.first?.kg, let to = weights.last?.kg { s.weightDelta = to - from }
        let doses = medicacion.doses.filter { inside($0.date) }
        s.doses = doses.count
        s.lastDose = doses.last.map { "\($0.dose)" }
        s.habits = HabitDays.rate(HabitDays.elapsed(HabitDays.between(start, end, reviews: reviews), today: today))
        s.done = tasks.filter { $0.done && ($0.completed.map(inside) ?? false) }.count
        let sleeps = diarySeries("sueno_h", from: start, to: end)
        if !sleeps.isEmpty { s.sleep = sleeps.reduce(0) { $0 + $1.1 } / Double(sleeps.count) }
        return s
    }
}

/// El mes frente al anterior, una fila por dato. Solo sale lo que tiene algo en alguno de los dos.
private struct MonthComparison: View {
    let now: MonthStats
    let before: MonthStats
    let name: String
    let previousName: String
    /// Hasta qué día se cuenta el mes anterior, si no es entero.
    let until: Int?

    private struct Row: Identifiable { var id: String; var before: String; var now: String; var change: String }

    private var rows: [Row] {
        var out: [Row] = []
        func signed(_ v: Double, _ digits: Int, _ unit: String) -> String { abs(v) < 0.05 ? "igual" : (v > 0 ? "+" : "") + fmt(v, digits, unit: unit) }
        func change(_ a: Double?, _ b: Double?, digits: Int = 1, unit: String) -> String { a.flatMap { a in b.map { signed(a - $0, digits, unit) } } ?? "–" }
        if now.weightDelta != nil || before.weightDelta != nil {
            out.append(Row(id: "Cambio de peso", before: fmtDelta(before.weightDelta), now: fmtDelta(now.weightDelta), change: change(now.weightDelta, before.weightDelta, unit: " kg")))
        }
        if now.habits != nil || before.habits != nil {
            let points = now.habits.flatMap { a in before.habits.map { Int((a * 100).rounded()) - Int(($0 * 100).rounded()) } }
            out.append(Row(id: "Hábitos", before: before.habits.map(percentText) ?? "–", now: now.habits.map(percentText) ?? "–",
                           change: points.map { $0 == 0 ? "igual" : ($0 > 0 ? "+" : "") + plural($0, "punto", "puntos") } ?? "–"))
        }
        if now.done + before.done > 0 { out.append(count("Tareas hechas", now.done, before.done)) }
        if now.sleep != nil || before.sleep != nil {
            out.append(Row(id: "Sueño medio", before: fmt(before.sleep, unit: before.sleep == nil ? "" : " h"), now: fmt(now.sleep, unit: now.sleep == nil ? "" : " h"), change: change(now.sleep, before.sleep, unit: " h")))
        }
        if now.doses + before.doses > 0 { out.append(count("Pinchazos", now.doses, before.doses)) }
        return out
    }

    private func count(_ title: String, _ a: Int, _ b: Int) -> Row {
        Row(id: title, before: "\(b)", now: "\(a)", change: a == b ? "igual" : (a > b ? "+" : "") + "\(a - b)")
    }

    var body: some View {
        let rows = rows
        if !rows.isEmpty {
            Card(title: "Frente a \(previousName)", icon: "arrow.left.arrow.right") {
                Grid(alignment: .trailing, horizontalSpacing: 24, verticalSpacing: 8) {
                    GridRow {
                        Text("").gridColumnAlignment(.leading)
                        Text(capitalizedFirst(previousName)); Text(capitalizedFirst(name)); Text("Cambio")
                    }.font(.caption).foregroundStyle(.secondary)
                    ForEach(rows) { r in
                        GridRow {
                            Text(r.id).frame(maxWidth: .infinity, alignment: .leading)
                            Text(r.before).foregroundStyle(.secondary)
                            Text(r.now).fontWeight(.medium)
                            Text(r.change).foregroundStyle(r.change == "igual" || r.change == "–" ? .secondary : .primary)
                        }.monospacedDigit()
                    }
                }
                if let until { Text("De \(previousName) se cuenta solo hasta el día \(until), para comparar los mismos días.").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}
