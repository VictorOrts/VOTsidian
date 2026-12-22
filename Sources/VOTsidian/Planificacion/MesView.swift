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

    var body: some View {
        let _ = BodyCounter.hit("MesView")
        let inMonth = { (d: Date) in d >= start && d <= end }
        let weights = store.weight.records.filter { inMonth($0.date) }
        let before = store.weight.records.last { $0.date < start }
        let from = before?.kg ?? weights.first?.kg
        let to = weights.last?.kg
        let doses = store.medicacion.doses.filter { inMonth($0.date) }
        let done = store.tasks.filter { $0.done && ($0.completed.map(inMonth) ?? false) }
        let weekKeys = store.reviews.keys.sorted().filter { DayKey.monday(ofWeek: $0).map(inMonth) ?? false }
        let weekPct: [(String, Double)] = weekKeys.compactMap { k in
            store.reviews[k]?.rate(today: DayKey.today()).map { ("S" + k.suffix(2), $0 * 100) }
        }
        let avg = weekPct.isEmpty ? nil : weekPct.reduce(0) { $0 + $1.1 } / Double(weekPct.count)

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
                    Tile(title: "Peso", value: (from != nil && to != nil) ? fmtDelta(to! - from!) : "–",
                         note: to.map { "ahora \(fmt($0, unit: " kg"))" + (weights.isEmpty ? "" : " · \(weights.count) \(weights.count == 1 ? "pesaje" : "pesajes")") } ?? "sin pesaje este mes",
                         tint: (from != nil && to != nil && to! < from!) ? Brand.accent : nil)
                    Tile(title: "Pinchazos", value: "\(doses.count)", note: doses.last.map { "dosis \($0.dose)" })
                    Tile(title: "Hábitos", value: avg.map { "\(Int($0)) %" } ?? "–", note: "media de \(weekPct.count) \(weekPct.count == 1 ? "semana" : "semanas")")
                    Tile(title: "Tareas hechas", value: "\(done.count)")
                }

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
