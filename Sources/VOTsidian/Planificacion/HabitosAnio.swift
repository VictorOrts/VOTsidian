import SwiftUI

/// Los hábitos de un día: cuántos se hicieron de cuántos había. `total` 0 es un día sin apuntar.
struct HabitDay: Equatable {
    var date: Date
    var done: Int
    var total: Int
    var complete: Bool { total > 0 && done == total }
}

/// Los hábitos día a día, sacados de las notas de cada semana (puro).
enum HabitDays {
    /// `habit`: solo ese hábito; sin él, todos los de cada semana.
    static func between(_ from: Date, _ to: Date, reviews: [String: WeekReview], habit: String? = nil) -> [HabitDay] {
        let wanted = habit.map(MD.fold)
        var out: [HabitDay] = []
        var day = from
        var habits: [HabitWeek] = []
        while day <= to {
            let i = WeekReview.index(of: day)
            if i == 0 || out.isEmpty {
                habits = reviews[DayKey.weekKey(day)]?.habits ?? []
                if let wanted { habits = habits.filter { MD.fold($0.name) == wanted } }
            }
            out.append(HabitDay(date: day, done: habits.filter { $0.days[i] }.count, total: habits.count))
            day = DayKey.adding(days: 1, to: day)
        }
        return out
    }

    /// Los días que ya cuentan: los pasados y, si se ha marcado algo, hoy (como `WeekReview.elapsedDays`).
    static func elapsed(_ days: [HabitDay], today: Date) -> [HabitDay] {
        days.filter { $0.date < today || ($0.date == today && $0.done > 0) }
    }

    /// Cumplimiento de 0 a 1 de los días dados, o `nil` si no hay nada apuntado.
    static func rate(_ days: [HabitDay]) -> Double? {
        let total = days.reduce(0) { $0 + $1.total }
        return total > 0 ? Double(days.reduce(0) { $0 + $1.done }) / Double(total) : nil
    }

    /// Días completos seguidos: los de ahora y la mejor racha. Hoy a medias no la corta: aún se puede acabar.
    static func streaks(_ days: [HabitDay], today: Date) -> (current: Int, best: Int) {
        var run = 0, best = 0
        for d in days where d.date < today || (d.date == today && d.complete) {
            run = d.complete ? run + 1 : 0
            best = max(best, run)
        }
        return (run, best)
    }
}

/// El año en cuadros, uno por día: cada columna es una semana. Un clic lleva a esa semana.
struct HabitYearCard: View {
    @Environment(Store.self) private var store
    let open: (Date) -> Void
    @State private var back = 0
    @State private var habit = ""
    @State private var width: CGFloat = 640
    @State private var hovered: HabitDay?

    private nonisolated static let left: CGFloat = 18, top: CGFloat = 16

    var body: some View {
        let _ = BodyCounter.hit("HabitYearCard")
        let cal = DayKey.calendar(), today = store.today
        let year = cal.component(.year, from: today) - back
        let first = DayKey.make(year, 1, 1) ?? today, last = DayKey.make(year, 12, 31) ?? today
        let days = HabitDays.between(first, last, reviews: store.reviews, habit: habit.isEmpty ? nil : habit)
        let done = HabitDays.elapsed(days, today: today)
        let streaks = HabitDays.streaks(done, today: today)
        // Días de la primera columna que son del año anterior.
        let lead = WeekReview.index(of: first)
        let columns = (lead + days.count + 6) / 7
        let side = max(4, (width - Self.left) / CGFloat(columns))
        Card(title: "El año", icon: "square.grid.3x3.fill", info: "Cada cuadro es un día y cada columna, una semana: más color, más hábitos cumplidos. Un clic en un día abre su semana.") {
            HStack {
                Button { back += 1 } label: { Image(systemName: "chevron.left").accessibilityLabel("Año anterior") }
                Text(String(year)).font(.headline).monospacedDigit()
                Button { back -= 1 } label: { Image(systemName: "chevron.right").accessibilityLabel("Año siguiente") }.disabled(back == 0)
                ChoiceMenu(options: [""] + store.habitNames, current: habit, width: 170, emptyLabel: "Todos los hábitos") { habit = $0 }
                Spacer()
                Text(summary(rate: HabitDays.rate(done), complete: done.filter(\.complete).count, streaks: streaks)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Canvas { ctx, _ in
                for (i, name) in ["L", "M", "X", "J", "V", "S", "D"].enumerated() where i % 2 == 0 {
                    ctx.draw(Text(name).font(.system(size: 9)).foregroundStyle(.secondary), at: CGPoint(x: 5, y: Self.top + (CGFloat(i) + 0.5) * side))
                }
                for (i, d) in days.enumerated() {
                    let x = Self.left + CGFloat((lead + i) / 7) * side, y = Self.top + CGFloat((lead + i) % 7) * side
                    if cal.component(.day, from: d.date) == 1 {
                        ctx.draw(Text(DayKey.esLong(d.date, .dateTime.month(.abbreviated))).font(.system(size: 9)).foregroundStyle(.secondary), at: CGPoint(x: x, y: 6), anchor: .leading)
                    }
                    let box = Path(roundedRect: CGRect(x: x, y: y, width: side - 2, height: side - 2), cornerRadius: 2)
                    if d.date > today { ctx.stroke(box, with: .color(.secondary.opacity(0.12)), lineWidth: 0.5); continue }
                    ctx.fill(box, with: .color(d.total == 0 ? .secondary.opacity(0.1) : Brand.accent.opacity(d.done == 0 ? 0.12 : 0.25 + 0.75 * Double(d.done) / Double(d.total))))
                    if d.date == today { ctx.stroke(box, with: .color(.primary.opacity(0.6)), lineWidth: 1) }
                }
            }
            .frame(height: Self.top + side * 7)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onContinuousHover { phase in
                if case .active(let p) = phase { hovered = Self.day(at: p, days: days, lead: lead, side: side) } else { hovered = nil }
            }
            .onTapGesture(coordinateSpace: .local) { p in
                if let d = Self.day(at: p, days: days, lead: lead, side: side), d.date <= today { open(d.date) }
            }
            .accessibilityLabel("Hábitos de \(String(year))")
            .accessibilityValue(summary(rate: HabitDays.rate(done), complete: done.filter(\.complete).count, streaks: streaks))
            Text(caption(today)).font(.caption).foregroundStyle(.secondary)
        }
    }

    nonisolated static func day(at p: CGPoint, days: [HabitDay], lead: Int, side: CGFloat) -> HabitDay? {
        guard p.x >= left, p.y >= top, p.y < top + side * 7 else { return nil }
        let i = Int((p.x - left) / side) * 7 + Int((p.y - top) / side) - lead
        return days.indices.contains(i) ? days[i] : nil
    }

    private func summary(rate: Double?, complete: Int, streaks: (current: Int, best: Int)) -> String {
        guard let rate else { return "Sin apuntar" }
        return "\(percentText(rate)) · \(plural(complete, "día completo", "días completos"))"
            + (back == 0 ? " · racha \(streaks.current)" : "") + " · mejor \(streaks.best)"
    }

    private func caption(_ today: Date) -> String {
        guard let d = hovered, d.date <= today else { return "Gris: sin apuntar. Pasa el ratón por un día para ver cuál es." }
        return capitalizedFirst(longDate(d.date)) + ": " + (d.total == 0 ? "sin apuntar" : habit.isEmpty ? "\(d.done) de \(d.total) hábitos" : d.done > 0 ? "hecho" : "sin hacer")
    }
}
