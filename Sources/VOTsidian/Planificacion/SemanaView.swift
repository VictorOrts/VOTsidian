import SwiftUI

struct SemanaView: View {
    @Environment(Store.self) private var store
    @State private var offset = 0
    @State private var showHabits = false

    private var monday: Date { DayKey.adding(days: offset * 7, to: DayKey.weekStart(Date())) }
    private var key: String { DayKey.weekKey(monday) }

    var body: some View {
        let _ = BodyCounter.hit("SemanaView")
        let review = store.reviews[key]
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Button { offset -= 1 } label: { Image(systemName: "chevron.left").accessibilityLabel("Anterior") }
                    Text(offset == 0 ? "Esta semana" : "Semana \(key.suffix(2))").font(.title3.weight(.semibold))
                    Button { offset += 1 } label: { Image(systemName: "chevron.right").accessibilityLabel("Siguiente / abrir") }.disabled(offset >= 0)
                    if offset != 0 { Button("Volver a esta semana") { offset = 0 } }
                    Spacer()
                    Text("\(shortDate(monday)) – \(shortDate(DayKey.adding(days: 6, to: monday)))").foregroundStyle(.secondary)
                    Button { showHabits = true } label: { Label("Cambiar hábitos", systemImage: "slider.horizontal.3") }.controlSize(.small)
                }

                if let review {
                    habitGrid(review)
                    weekTiles(review)
                    doneCard
                } else {
                    ContentUnavailableView {
                        Label("Sin hábitos en la semana \(key.suffix(2))", systemImage: "calendar.badge.plus")
                    } description: {
                        Text("No se apuntó nada esa semana. Puedes crearla y marcarla ahora.")
                    } actions: {
                        Button("Crear la semana") { store.createReview(key: key, monday: monday) }.buttonStyle(.borderedProminent)
                    }
                }
                trend
                heatmap
                if review != nil { Button("Abrir la nota de la semana") { store.pendingNote = store.reviewFile(key) }.buttonStyle(.accentLink) }
            }
            .padding(24)
            .readableWidth()
        }
        .navigationTitle("Hábitos")
        .onAppear { store.ensureThisWeek() }
        .sheet(isPresented: $showHabits) { HabitsSheet() }
    }

    private func weekTiles(_ r: WeekReview) -> some View {
        let today = DayKey.today()
        let now = r.progress(today: today), rate = r.rate(today: today)
        let prevKey = DayKey.weekKey(DayKey.adding(days: -7, to: monday))
        let prev = store.reviews[prevKey]
        let prevPct = prev?.rate(today: today)
        let best = r.habits.max { $0.count < $1.count }
        return TileRow {
            Tile(title: "Cumplimiento", value: rate.map { "\(Int($0 * 100)) %" } ?? "–",
                 note: rate == nil ? "aún sin marcar" : "\(now.done) de \(now.possible)" + (offset == 0 ? " hasta hoy" : " hábitos"), tint: (rate ?? 0) >= 0.8 ? Brand.accent : nil)
            Tile(title: "Semana anterior", value: prevPct.map { "\(Int($0 * 100)) %" } ?? "–", note: prevPct == nil ? "sin apuntar" : "semana \(prevKey.suffix(2))")
            Tile(title: "Racha", value: "\(streak) \(streak == 1 ? "semana" : "semanas")", note: "con el 80 % o más", tint: streak >= 3 ? Brand.accent : nil)
            Tile(title: "Mejor hábito", value: best.map { $0.count > 0 ? $0.name : "–" } ?? "–", note: best.flatMap { $0.count > 0 ? "\($0.count) / 7 días" : nil })
        }
    }

    /// Mapa de calor estilo GitHub: cada columna es una semana y cada fila un día; más oscuro = más hábitos cumplidos.
    private var heatmap: some View {
        let keys = (0..<12).map { DayKey.weekKey(DayKey.adding(days: -$0 * 7, to: DayKey.weekStart(Date()))) }.reversed()
        let weeks = Array(keys)
        return Card(title: "Mapa de calor · 12 semanas", icon: "square.grid.3x3.fill") {
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 4) {
                    ForEach(["L", "M", "X", "J", "V", "S", "D"], id: \.self) { Text($0).font(.caption2).foregroundStyle(.secondary).frame(height: 18) }
                }
                ForEach(weeks, id: \.self) { k in
                    VStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { d in
                            let r = store.reviews[k]
                            let total = r?.habits.count ?? 0
                            let done = r?.habits.filter { $0.days[d] }.count ?? 0
                            RoundedRectangle(cornerRadius: 3)
                                .fill(total == 0 ? Color.secondary.opacity(0.1) : Brand.accent.opacity(done == 0 ? 0.12 : 0.25 + 0.75 * Double(done) / Double(total)))
                                .frame(maxWidth: .infinity).frame(height: 18)
                                .help(total == 0 ? "Sin apuntar" : "\(done) de \(total) hábitos")
                        }
                        Text(k.suffix(2)).font(.system(size: 8)).foregroundStyle(.tertiary)
                    }
                }
            }
            Text("Cada cuadro es un día. Gris: semana sin apuntar.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var streak: Int {
        let keys = store.reviews.keys.sorted().reversed().filter { $0 <= key }
        var n = 0
        for k in keys {
            guard let r = store.reviews[k], r.totalPossible > 0 else { break }
            let pct = Double(r.totalDone) / Double(r.totalPossible)
            if pct >= 0.8 { n += 1 } else if k == key { continue } else { break }
        }
        return n
    }

    private var doneCard: some View {
        let end = DayKey.adding(days: 6, to: monday)
        let done = store.tasks.filter { t in t.done && (t.completed.map { $0 >= monday && $0 <= end } ?? false) }
        return Card(title: "Hecho esta semana", icon: "checkmark.seal") {
            if done.isEmpty { EmptyNote("Ninguna tarea completada con fecha en estos días.", icon: "checkmark.seal") }
            ForEach(done) { t in
                HStack { Image(systemName: "checkmark.circle.fill").foregroundStyle(Brand.accent); Text(MDParser.inline(t.text)); Spacer(); Text(t.noteName).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }

    /// La letra del día marca o quita todos sus hábitos.
    private func dayHeader(_ r: WeekReview, _ d: Int) -> some View {
        let day = DayKey.adding(days: d, to: monday)
        let all = !r.habits.isEmpty && r.habits.allSatisfy { $0.days[d] }
        return Button { store.setAllHabits(on: day, done: !all) } label: {
            Text(["L", "M", "X", "J", "V", "S", "D"][d]).font(.caption.weight(day == DayKey.today() ? .bold : .regular))
                .foregroundStyle(day == DayKey.today() ? Brand.accent : .secondary)
                .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(all ? "Quitar todos los de \(longDate(day))" : "Marcar todos los de \(longDate(day))")
        .accessibilityLabel((all ? "Quitar todos, " : "Marcar todos, ") + longDate(day))
    }

    private func habitGrid(_ r: WeekReview) -> some View {
        Card(title: "Hábitos de la semana", icon: "checkmark.square", info: "Pulsa la letra de un día para marcar todos sus hábitos.") {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    Text("")
                    ForEach(0..<7, id: \.self) { d in dayHeader(r, d) }
                    Text("Total").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(r.habits, id: \.name) { h in
                    GridRow {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(h.name)
                            if !h.criterion.isEmpty { Text(h.criterion).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                        }.frame(width: 180, alignment: .leading).gridColumnAlignment(.leading)
                        ForEach(0..<7, id: \.self) { d in
                            Button { store.toggleHabit(key: key, habit: h.name, day: d) } label: {
                                RoundedRectangle(cornerRadius: Brand.radiusSmall)
                                    .fill(h.days[d] ? Brand.accent : Color.secondary.opacity(0.16))
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .overlay { if h.days[d] { Image(systemName: "checkmark").foregroundStyle(.white).font(.caption.bold()) } }
                            }.buttonStyle(.plain)
                            .accessibilityLabel("\(h.name), día \(d + 1)")
                            .accessibilityValue(h.days[d] ? "hecho" : "pendiente")
                        }
                        Text("\(h.count) / 7").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var trend: some View {
        let keys = (0..<8).map { DayKey.weekKey(DayKey.adding(days: -$0 * 7, to: DayKey.weekStart(Date()))) }.reversed()
        let habits = store.habitNames
        return Card(title: "Últimas 8 semanas", icon: "chart.bar") {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    Text("")
                    ForEach(Array(keys), id: \.self) { Text("S" + $0.suffix(2)).font(.caption2).foregroundStyle(.secondary) }
                    Text("8 sem").font(.caption2).foregroundStyle(.secondary)
                }
                ForEach(habits, id: \.self) { h in
                    GridRow {
                        Text(h).gridColumnAlignment(.leading)
                        ForEach(Array(keys), id: \.self) { k in
                            let c = store.reviews[k]?.habits.first { MD.fold($0.name) == MD.fold(h) }?.count
                            RoundedRectangle(cornerRadius: 4)
                                .fill(c == nil ? Color.secondary.opacity(0.1) : Brand.accent.opacity(0.15 + 0.85 * Double(c!) / 7))
                                .frame(maxWidth: .infinity).frame(height: 22)
                                .overlay { if let c { Text("\(c)").font(.caption2).foregroundStyle(c >= 5 ? .white : .primary) } }
                        }
                        let weeks = keys.compactMap { k in store.reviews[k].flatMap { r in r.habits.first { MD.fold($0.name) == MD.fold(h) }.map { (r.elapsedDays(today: DayKey.today()), $0) } } }
                        let possible = weeks.reduce(0) { $0 + $1.0 }
                        let done = weeks.reduce(0) { $0 + $1.1.days.prefix($1.0).filter { $0 }.count }
                        Text(possible == 0 ? "–" : "\(Int(Double(done) / Double(possible) * 100)) %")
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
                    }
                }
            }
            Text("Días cumplidos por semana. Gris: sin apuntar.").font(.caption).foregroundStyle(.secondary)
        }
    }
}


struct HabitsSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var defs: [HabitDef] = []
    @State private var newName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Hábitos").font(.title3.weight(.semibold))
            Text("Nombre y qué cuenta como cumplido.").font(.callout).foregroundStyle(.secondary)
            ForEach(defs.indices, id: \.self) { i in
                HStack {
                    TextField("Hábito", text: $defs[i].name).frame(width: 150)
                    TextField("Qué cuenta como cumplido", text: $defs[i].criterion)
                    Button { defs.remove(at: i) } label: { Image(systemName: "minus.circle").accessibilityLabel("Quitar") }.buttonStyle(.borderless).foregroundStyle(Brand.bad)
                }
            }
            HStack {
                TextField("Nuevo hábito", text: $newName).frame(width: 150).onSubmit(add)
                Button("Añadir", action: add).buttonStyle(.borderedProminent).disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Text("Se aplica a esta semana y a las siguientes. Las pasadas no cambian.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Guardar") {
                    store.saveHabits(defs.map { HabitDef(name: $0.name.trimmingCharacters(in: .whitespaces), criterion: $0.criterion.trimmingCharacters(in: .whitespaces)) }.filter { !$0.name.isEmpty })
                    dismiss()
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
        }
        .padding(22).frame(minWidth: 620)
        .onAppear { defs = store.habitDefs }
    }

    private func add() {
        let t = newName.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        defs.append(HabitDef(name: t)); newName = ""
    }
}
