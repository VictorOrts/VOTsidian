import Charts
import SwiftUI

/// Orden y visibilidad de las tarjetas de Inicio. Se guarda como «id:1,id:0,…» (1 visible, 0 oculta).
enum HomeCard: String, CaseIterable, Identifiable {
    case atencion, hoy, peso, medicacion, tareas, habitos, mascota, nutricion
    var id: String { rawValue }
    var title: String {
        switch self {
        case .atencion: "Atención"
        case .hoy: "Hoy"
        case .peso: "Peso"
        case .medicacion: "Medicación"
        case .tareas: "Tareas de la semana"
        case .habitos: "Hábitos"
        case .mascota: "Mascota"
        case .nutricion: "Plan nutricional"
        }
    }
    var full: Bool { self == .atencion || self == .hoy }
    /// Módulo del que es la tarjeta: si está oculto, la tarjeta tampoco sale.
    var module: Module? {
        switch self {
        case .peso: .peso
        case .medicacion: .medicacion
        case .mascota: .mascota
        case .nutricion: .nutricion
        default: nil
        }
    }
}

struct HomeLayout: Equatable {
    var items: [(card: HomeCard, visible: Bool)]

    static let standard = HomeLayout(items: HomeCard.allCases.map { ($0, true) })

    static func == (a: HomeLayout, b: HomeLayout) -> Bool { a.items.map(\.card) == b.items.map(\.card) && a.items.map(\.visible) == b.items.map(\.visible) }

    init(items: [(card: HomeCard, visible: Bool)]) { self.items = items }

    /// Lee lo guardado; ignora ids desconocidos y añade al final las tarjetas nuevas.
    init(raw: String) {
        var out: [(HomeCard, Bool)] = []
        for part in raw.split(separator: ",") {
            let kv = part.split(separator: ":")
            guard kv.count == 2, let c = HomeCard(rawValue: String(kv[0])), !out.contains(where: { $0.0 == c }) else { continue }
            out.append((c, kv[1] != "0"))
        }
        for c in HomeCard.allCases where !out.contains(where: { $0.0 == c }) { out.append((c, true)) }
        self.items = out
    }

    var raw: String { items.map { "\($0.card.rawValue):\($0.visible ? 1 : 0)" }.joined(separator: ",") }

    mutating func move(_ card: HomeCard, by delta: Int) {
        guard let i = items.firstIndex(where: { $0.card == card }) else { return }
        let j = min(max(i + delta, 0), items.count - 1)
        guard i != j else { return }
        items.swapAt(i, j)
    }

    mutating func setVisible(_ card: HomeCard, _ v: Bool) {
        if let i = items.firstIndex(where: { $0.card == card }) { items[i].visible = v }
    }

    /// Filas para pintar: las tarjetas anchas van solas y las medianas de dos en dos.
    var rows: [[HomeCard]] {
        var rows: [[HomeCard]] = []
        var pending: HomeCard?
        for (c, v) in items where v {
            if c.full {
                if let p = pending { rows.append([p]); pending = nil }
                rows.append([c])
            } else if let p = pending { rows.append([p, c]); pending = nil }
            else { pending = c }
        }
        if let p = pending { rows.append([p]) }
        return rows
    }
}

struct InicioView: View {
    @Environment(Store.self) private var store
    let go: (Screen) -> Void
    @AppStorage("inicioLayout") private var layoutRaw = ""
    /// Con el panel Hoy a la derecha, la tarjeta «Hoy» repetiría lo mismo: no sale (salvo al personalizar).
    @AppStorage("todayPanel") private var panelOn = true
    @State private var customizing = ProcessInfo.processInfo.environment["VOT_CUSTOMIZE"] != nil

    private var upcomingTasks: [TaskItem] {
        let limit = DayKey.adding(days: 7, to: DayKey.today())
        return store.tasks.filter { t in
            !t.done && ((t.due.map { $0 <= limit } ?? false) || (t.scheduled.map { $0 <= limit } ?? false))
        }.sorted { ($0.due ?? $0.scheduled ?? .distantFuture) < ($1.due ?? $1.scheduled ?? .distantFuture) }
    }

    /// Cuenta sin ordenar: el resumen solo necesita el número.
    private var upcomingCount: Int {
        let limit = DayKey.adding(days: 7, to: DayKey.today())
        return store.tasks.reduce(0) { n, t in
            n + (!t.done && ((t.due.map { $0 <= limit } ?? false) || (t.scheduled.map { $0 <= limit } ?? false)) ? 1 : 0)
        }
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        return h < 6 ? "Buenas noches" : h < 14 ? "Buenos días" : h < 21 ? "Buenas tardes" : "Buenas noches"
    }

    private var summary: String {
        var parts: [String] = []
        if store.isVisible(.peso), let r = store.weight.remainingKg, r > 0 { parts.append("Faltan \(fmt(r)) kg para tu objetivo") }
        // Atrasado ya sale en «Atención» y en su tarjeta: aquí solo lo que viene.
        if store.isVisible(.medicacion), let d = store.medicacion.daysUntilNext, d >= 0, let main = store.medicacion.main {
            parts.append("\(main.act) de \(main.name) \(relativeDays(d))")
        }
        let pills = store.medicacion.pending().filter { $0.med.every == 1 }.count
        if store.isVisible(.medicacion), pills > 0 { parts.append(pills == 1 ? "1 toma pendiente hoy" : "\(pills) medicamentos por tomar hoy") }
        let n = upcomingCount
        if n > 0 { parts.append("\(n) \(n == 1 ? "tarea" : "tareas") esta semana") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        let _ = BodyCounter.hit("InicioView")
        let _ = store.today   // se rehace al cambiar de día
        ScrollView {
            // Perezoso: lo de abajo no se construye hasta que se ve.
            LazyVStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(greeting).font(.system(size: 30, weight: .bold, design: .rounded))
                        Text(capitalizedFirst(longDate(Date()))).font(.title3).foregroundStyle(.secondary)
                        if !summary.isEmpty { Text(summary).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Button { customizing.toggle() } label: { Label(customizing ? "Listo" : "Personalizar", systemImage: customizing ? "checkmark" : "slider.horizontal.3") }
                        .controlSize(.small)
                }
                let layout = HomeLayout(raw: layoutRaw)
                // Se pinta sin las tarjetas de módulos ocultos, pero los cambios se guardan sobre el orden completo.
                let shown = HomeLayout(items: layout.items.filter { ($0.card.module.map { !store.hiddenModules.contains($0) } ?? true) && (customizing || !panelOn || $0.card != .hoy) })
                Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                    ForEach(Array(shown.rows.enumerated()), id: \.offset) { _, row in
                        GridRow {
                            if row.count == 2 {
                                homeCard(row[0], layout); homeCard(row[1], layout)
                            } else if row[0].full {
                                homeCard(row[0], layout).gridCellColumns(2)
                            } else {
                                homeCard(row[0], layout); Color.clear
                            }
                        }
                    }
                }
                if customizing { hiddenCards(layout) }
            }
            .padding(28)
            .readableWidth()
        }
        .navigationTitle("Inicio")
        .onAppear { store.ensureThisWeek() }
    }

    // MARK: Hoy

    private var todayCard: some View {
        let today = DayKey.today()
        let items = (store.agenda(from: today, to: today)[DayKey.string(today)] ?? []).filter { $0.kind != .done && $0.kind != .diary }
        let overdue = store.tasks.filter { !$0.done && ($0.due.map { $0 < today } ?? false) }
        return Card(title: "Hoy", icon: "sun.max", actionTitle: "Mi día", action: { go(.dia) }) {
            CaptureField()
            HStack(spacing: 12) {
                Spacer()
                Button { store.openToday() } label: { Label("Nota de hoy", systemImage: "note.text") }.controlSize(.small)
                Button { store.showEmpezar = true } label: { Label("Empezar el día", systemImage: "sunrise") }.controlSize(.small)
                Button { store.showCierre = true } label: { Label("Cerrar el día", systemImage: "moon.stars") }.controlSize(.small)
            }
            ForEach(overdue.prefix(4)) { TaskRow(task: $0) }
            ForEach(items.prefix(8)) { it in
                if let t = it.task { TaskRow(task: t) }
                else {
                    HStack(spacing: 9) {
                        Image(systemName: it.kind.icon).foregroundStyle(it.kind.color).frame(width: 18)
                        if let h = it.timeText { Text(h).monospacedDigit().foregroundStyle(.secondary) }
                        Text(MDParser.inline(it.title))
                        if !it.detail.isEmpty { Text(it.detail).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        if let s = it.screen { Button { go(s) } label: { Image(systemName: "chevron.right").accessibilityLabel("Siguiente / abrir") }.buttonStyle(.borderless).foregroundStyle(.tertiary) }
                    }
                }
            }
            if items.isEmpty && overdue.isEmpty { EmptyNote("Nada programado para hoy.", icon: "checkmark.circle") }
        }
    }

    @ViewBuilder private func homeCard(_ c: HomeCard, _ layout: HomeLayout) -> some View {
        Group {
            switch c {
            case .atencion: attention
            case .hoy: todayCard
            case .peso: pesoCard
            case .medicacion: medicacionCard
            case .tareas: tasksCard
            case .habitos: weekCard
            case .mascota: mascotaCard
            case .nutricion: nutritionCard
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if customizing {
                HStack(spacing: 2) {
                    Button { var l = layout; l.move(c, by: -1); layoutRaw = l.raw } label: { Image(systemName: "arrow.up").accessibilityLabel("Subir") }.help("Subir")
                    Button { var l = layout; l.move(c, by: 1); layoutRaw = l.raw } label: { Image(systemName: "arrow.down").accessibilityLabel("Bajar") }.help("Bajar")
                    Button { var l = layout; l.setVisible(c, false); layoutRaw = l.raw } label: { Image(systemName: "eye.slash").accessibilityLabel("Ocultar") }.help("Ocultar")
                }
                .buttonStyle(.bordered).controlSize(.small).padding(10)
            }
        }
        .overlay { if customizing { RoundedRectangle(cornerRadius: Brand.radiusLarge).stroke(Brand.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])) } }
    }

    @ViewBuilder private func hiddenCards(_ layout: HomeLayout) -> some View {
        let hidden = layout.items.filter { !$0.visible && ($0.card.module.map { !store.hiddenModules.contains($0) } ?? true) }.map(\.card)
        HStack(spacing: 10) {
            Text("Ocultas:").foregroundStyle(.secondary)
            if hidden.isEmpty { Text("ninguna").foregroundStyle(.secondary) }
            ForEach(hidden) { c in
                Button { var l = layout; l.setVisible(c, true); layoutRaw = l.raw } label: { Label(c == .medicacion ? store.medicacion.name : c == .mascota ? store.mascota.name : c.title, systemImage: "eye") }.controlSize(.small)
            }
            Spacer()
            Button("Restablecer orden") { layoutRaw = "" }.controlSize(.small)
        }
    }

    @ViewBuilder private var attention: some View {
        let list = store.currentAlerts
        Card(title: list.isEmpty ? "Todo al día" : "Atención", icon: list.isEmpty ? "checkmark.seal" : "bell.badge") {
            AlertList(alerts: list, limit: 6, go: go)
        }
    }

    // MARK: Peso

    private var pesoCard: some View {
        let w = store.weight
        return Card(title: "Peso", icon: "scalemass", actionTitle: "Abrir", action: { go(.peso) }) {
            QuickWeightField()
            if let l = w.last {
                HStack(spacing: 20) {
                    Ring(progress: w.progress, color: Brand.accent) {
                        VStack(spacing: 0) {
                            Text("\(Int(w.progress * 100))%").font(.system(size: 26, weight: .bold, design: .rounded))
                            Text("del camino").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        // En una línea: con la pantalla estrecha (panel Hoy abierto) se partía en «101,0» y «kg».
                        Text(fmt(l.kg, unit: " kg")).font(.system(size: 38, weight: .bold, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6)
                        // Corto, para que no se parta en la tarjeta estrecha: lo de «respecto al anterior», en la ayuda.
                        Text(DayKey.dmy(l.date) + (w.previous.map { " · \(fmtDelta(l.kg - $0.kg))" } ?? ""))
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                            .help(w.previous.map { "\(fmtDelta(l.kg - $0.kg)) respecto al registro anterior (\(DayKey.dmy($0.date)))" } ?? "")
                        VStack(alignment: .leading, spacing: 2) {
                            Label("\(fmt(w.achievedKg)) kg \(w.achievedWord)", systemImage: w.gaining ? "arrow.up.right" : "arrow.down.right").foregroundStyle(Brand.accent)
                            if let left = w.remainingText { Text(left) }
                        }.font(.callout).lineLimit(1)
                    }
                }
                Sparkline(records: thinnedKeepingExtremes(w.records, to: 120), goal: w.hasGoal ? w.goalKg : nil).frame(height: 70)
                let days = DayKey.days(from: l.date, to: DayKey.today())
                if days > 31 {
                    Label("Hace \(days) días que no registras el peso.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Brand.warn).font(.callout)
                }
            } else {
                EmptyNote("Sin registros de peso.")
            }
        }
    }

    // MARK: Medicación

    private var medicacionCard: some View {
        let m = store.medicacion
        let daily = m.active().filter { $0.every == 1 }
        return Card(title: m.name, icon: m.main?.icon ?? "pills", actionTitle: "Abrir", action: { go(.medicacion) }) {
            if let main = m.main, let last = m.last, let next = m.next, let d = m.daysUntilNext {
                let color: Color = d < 0 ? Brand.bad : d == 0 ? Brand.warn : Brand.accent
                HStack(spacing: 20) {
                    Ring(progress: d <= 0 ? 1 : 1 - Double(d) / Double(m.everyDays), color: color) {
                        VStack(spacing: 0) {
                            Text(d == 0 ? "hoy" : "\(abs(d))").font(.system(size: 30, weight: .bold, design: .rounded))
                            if d != 0 { Text(d < 0 ? "de retraso" : d == 1 ? "día" : "días").font(.caption2).foregroundStyle(.secondary) }
                        }
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(d < 0 ? "Tocaba" : "Próximo").font(.caption).foregroundStyle(.secondary)
                        // Sin sitio para «Domingo, 18 de octubre» en una línea, la fecha corta.
                        ViewThatFits(in: .horizontal) {
                            Text(capitalizedFirst(longDate(next)))
                            Text(capitalizedFirst(DayKey.esLong(next, .dateTime.weekday(.abbreviated).day().month(.abbreviated))))
                        }.font(.title3.weight(.semibold)).lineLimit(1)
                        Text("Último: \(DayKey.dmy(last.date)) · \(last.dose) · \(last.site)").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Text("\(main.name) · " + plural(m.doses.count, main.act, main.act + "s") + " · cada \(m.everyDays) días").font(.callout).foregroundStyle(.secondary)
                    }
                }
                if d <= 1, m.last?.date != DayKey.today() {
                    Button { store.injectToday() } label: { Label(main.isInjection ? "Me pinché hoy" : "Tomada hoy", systemImage: "checkmark.circle") }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                        .help("Registra \(last.dose)" + (main.isInjection ? ", \(m.suggestedSite)" : "") + ". Se puede deshacer.")
                }
                // Las anteriores a la última, para ver el ritmo y las zonas (y no dejar un hueco junto a la tarjeta de Peso).
                let before = m.doses.dropLast().suffix(3).reversed()
                if !before.isEmpty {
                    Divider()
                    Text("Anteriores").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(Array(before)) { dose in
                        Text([DayKey.dmy(dose.date), dose.dose, dose.site].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            } else if daily.isEmpty {
                EmptyNote(m.meds.isEmpty ? "Sin medicamentos. Añádelos en \(m.name)." : "Nada que tomar hoy.")
            }
            // Las tomas diarias, con una casilla por toma.
            ForEach(daily) { med in
                HStack(spacing: 10) {
                    Image(systemName: med.icon).foregroundStyle(Brand.accent).frame(width: 18)
                    Text(med.name + (med.dose.isEmpty ? "" : " · \(med.dose)")).lineLimit(1)
                    Spacer()
                    IntakeChecks(med: med)
                }.font(.callout)
            }
        }
    }

    // MARK: Tareas, hábitos

    private var tasksCard: some View {
        Card(title: "Tareas · próximos 7 días", icon: "checklist", actionTitle: "Todas", action: { go(.tareas) }) {
            let upcoming = upcomingTasks
            if upcoming.isEmpty {
                EmptyNote("Nada pendiente en los próximos 7 días.", icon: "checkmark.circle")
                // Vacía, la tarjeta sirve para apuntar lo siguiente en vez de ocupar media fila sin nada.
                CaptureField(placeholder: "Añadir una tarea…", compact: true)
            } else {
                ForEach(upcoming.prefix(7)) { TaskRow(task: $0) }
            }
        }
    }

    private var weekCard: some View {
        let key = DayKey.weekKey(Date())
        let r = store.reviews[key]
        let todayIdx = (Calendar(identifier: .iso8601).component(.weekday, from: Date()) + 5) % 7
        return Card(title: "Hábitos · semana \(key.suffix(2))", icon: "checkmark.circle", actionTitle: "Abrir", action: { go(.semana) }) {
            if let r {
                AllHabitsButton(day: DayKey.today())
                ForEach(r.habits, id: \.name) { h in
                    // El nombre cede: en la tarjeta estrecha (panel Hoy abierto) se aplastaba el «2/7» y la fila crecía.
                    HStack(spacing: 10) {
                        Text(h.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 6) {
                            ForEach(0..<7, id: \.self) { d in
                                Button { store.toggleHabit(key: key, habit: h.name, day: d) } label: {
                                    Circle().fill(h.days[d] ? Brand.accent : Color.secondary.opacity(0.2))
                                        .frame(width: 16, height: 16)
                                        .overlay(Circle().stroke(d == todayIdx ? Color.primary.opacity(0.6) : .clear, lineWidth: 1.5))
                                }.buttonStyle(.plain).help("Marcar o desmarcar")
                            }
                        }
                        Text("\(h.count)/7").monospacedDigit().foregroundStyle(.secondary).fixedSize()
                    }
                }
                HStack(spacing: 10) {
                    Color.clear.frame(maxWidth: .infinity).frame(height: 1)   // el hueco del nombre: cada letra, bajo su círculo
                    HStack(spacing: 6) {
                        ForEach(["L", "M", "X", "J", "V", "S", "D"], id: \.self) { Text($0).font(.caption2).foregroundStyle(.secondary).frame(width: 16) }
                    }
                    Text("0/7").monospacedDigit().fixedSize().hidden()
                }
            } else {
                EmptyNote("Todavía no hay hábitos para esta semana.")
            }
        }
    }

    // MARK: Mascota, nutrición

    private var mascotaCard: some View {
        let n = store.mascota
        return Card(title: n.name, icon: "pawprint", actionTitle: "Abrir", action: { go(.mascota) }) {
            ForEach(Array(n.overdue.enumerated()), id: \.offset) { _, o in
                Label("\(o.title) vencida el \(DayKey.dmy(o.date))", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Brand.warn)
            }
            ForEach(Array(n.upcoming.prefix(3).enumerated()), id: \.offset) { _, u in
                Label("\(u.title): \(DayKey.dmy(u.date)) (\(relativeDays(DayKey.days(from: DayKey.today(), to: u.date))))", systemImage: "calendar")
            }
            if n.overdue.isEmpty && n.upcoming.isEmpty { Label("Sin citas ni vacunas programadas", systemImage: "checkmark.seal").foregroundStyle(.secondary) }
            if let last = n.visits.last { Text("Último registro: \(DayKey.dmy(last.date)) · \(last.tipo)").font(.callout).foregroundStyle(.secondary) }
        }
    }

    private var nutritionCard: some View {
        let p = store.plan
        return Card(title: "Plan nutricional", icon: "fork.knife", actionTitle: "Abrir", action: { go(.nutricion) }) {
            if p.kcal > 0 {
                HStack(spacing: 14) {
                    macro("kcal", fmt(p.kcal, 0), Brand.accent)
                    macro("proteína", fmt(p.protein, 0, unit: " g"), Brand.info)
                    macro("hidratos", fmt(p.carbs, 0, unit: " g"), Brand.amber)
                    macro("grasas", fmt(p.fat, 0, unit: " g"), Brand.violet)
                }
                if let l = store.weight.last { Text("\(fmt(p.protein / l.kg)) g de proteína por kg con tu peso actual").font(.callout).foregroundStyle(.secondary) }
            } else {
                EmptyNote("Sin plan cargado.")
            }
        }
    }

    private func macro(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 24, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 5) { Circle().fill(color).frame(width: 8, height: 8); Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1).fixedSize() }
        }
    }
}

struct Sparkline: View {
    let records: [WeightRecord]
    let goal: Double?

    var body: some View {
        let _ = BodyCounter.hit("Sparkline")
        let kgs = records.map(\.kg)
        let lo = (kgs + (goal.map { [$0] } ?? [])).min().map { $0 - 1 } ?? 0
        Chart {
            ForEach(records) { r in
                AreaMark(x: .value("Día", r.date), yStart: .value("Base", lo), yEnd: .value("kg", r.kg))
                    .foregroundStyle(LinearGradient(colors: [Brand.accent.opacity(0.35), Brand.accent.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Día", r.date), y: .value("kg", r.kg)).foregroundStyle(Brand.accent).interpolationMethod(.monotone)
            }
            if let l = records.last { PointMark(x: .value("Día", l.date), y: .value("kg", l.kg)).foregroundStyle(Brand.accent).symbolSize(60) }
            if let goal { RuleMark(y: .value("Objetivo", goal)).foregroundStyle(.secondary.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4])) }
        }
        .chartXAxis(.hidden).chartYAxis(.hidden)
        .chartYScale(domain: lo...((kgs.max() ?? lo) + 1))
        .chartXScale(range: .plotDimension(padding: 6))
    }
}
