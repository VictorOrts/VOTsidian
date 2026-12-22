import SwiftUI

struct TareasView: View {
    enum Filter: String, CaseIterable, Identifiable {
        case todas = "Todas", hoy = "Hoy", semana = "7 días", vencidas = "Vencidas", sinFecha = "Sin fecha"
        var id: String { rawValue }
    }

    @Environment(Store.self) private var store
    @State private var filter = Filter.todas
    @State private var search = ""
    @State private var byNote = false
    @State private var showDone = false
    @State private var allDone = false
    /// Selección múltiple: la tarea tal como era al marcarla. Si la nota cambia y otra tarea ocupa su línea, deja de contar.
    @State private var selecting = false
    @State private var picked: [String: TaskItem] = [:]

    private func matchesText(_ t: TaskItem, _ q: String) -> Bool {
        q.isEmpty || MD.fold(t.text).contains(q) || MD.fold(t.noteName).contains(q)
    }

    private func isPicked(_ t: TaskItem) -> Bool { picked[t.id]?.text == t.text }

    private func matches(_ t: TaskItem, _ q: String) -> Bool {
        let today = DayKey.today()
        let limit = DayKey.adding(days: 7, to: today)
        // Una subtarea sin fecha va dentro de su tarea; al buscar sí sale suelta.
        if !matchesText(t, q) || (t.nested && q.isEmpty) { return false }
        switch filter {
        case .todas: return true
        case .hoy: return (t.due ?? t.scheduled).map { $0 <= today } ?? false
        case .semana: return (t.due ?? t.scheduled).map { $0 <= limit } ?? false
        case .vencidas: return t.due.map { $0 < today } ?? false
        case .sinFecha: return t.due == nil && t.scheduled == nil
        }
    }

    var body: some View {
        let _ = BodyCounter.hit("TareasView")
        let _ = store.today   // se rehace al cambiar de día
        let q = MD.fold(search)
        let open = store.tasks.filter { !$0.done && matches($0, q) }
        let chosen = selecting ? open.filter(isPicked) : []
        let done = store.tasks.filter { $0.done && matchesText($0, q) }.sorted { ($0.completed ?? .distantPast) > ($1.completed ?? .distantPast) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                Card(title: "Nueva tarea", icon: "plus.circle", info: "Sin fecha en la frase va al Inbox. Entiende “mañana”, “el viernes a las 17:30”, “durante 1h”, “cada lunes”, “urgente” y 🔕.") {
                    CaptureField(placeholder: "Qué hay que hacer (ej: llamar al dentista el viernes a las 17:30)")
                }
                // Con el panel Hoy abierto no siempre cabe en una fila: entonces la búsqueda baja a la segunda.
                ViewThatFits(in: .horizontal) {
                    HStack { filterPicker; searchRow }
                    VStack(alignment: .leading, spacing: 10) { filterPicker; searchRow }
                }
                dropTargets(chosen)
                if byNote {
                    ForEach(Dictionary(grouping: open, by: \.noteName).keys.sorted(), id: \.self) { n in
                        section(n, open.filter { $0.noteName == n }.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) })
                    }
                } else {
                    let today = DayKey.today()
                    // Vence solo la fecha límite; una tarea programada para un día pasado sigue siendo «para hoy».
                    let overdueTasks = open.filter { ($0.due ?? .distantFuture) < today }
                    let rest = open.filter { ($0.due ?? .distantFuture) >= today }
                    let day = { (t: TaskItem) in t.due ?? t.scheduled }
                    let groups: [(String, [TaskItem])] = [
                        ("Vencidas", overdueTasks),
                        ("Hoy", rest.filter { day($0).map { $0 <= today } ?? false }),
                        ("Mañana", rest.filter { day($0) == DayKey.adding(days: 1, to: today) }),
                        ("Esta semana", rest.filter { day($0).map { $0 >= DayKey.adding(days: 2, to: today) && $0 <= DayKey.adding(days: 7, to: today) } ?? false }),
                        ("Más adelante", rest.filter { day($0).map { $0 > DayKey.adding(days: 7, to: today) } ?? false }),
                        ("Sin fecha", rest.filter { day($0) == nil }),
                    ]
                    ForEach(groups.filter { !$0.1.isEmpty }, id: \.0) { g in
                        section(g.0, g.1.sorted { a, b in a.priority != b.priority ? a.priority > b.priority : (a.due ?? .distantFuture) < (b.due ?? .distantFuture) })
                    }
                    if open.isEmpty { EmptyNote(emptyText, icon: "checkmark.circle") }
                }
                if !done.isEmpty {
                    // Al buscar se abren solas: lo que se busca puede estar ya hecho.
                    DisclosureGroup(isExpanded: Binding(get: { showDone || !q.isEmpty }, set: { showDone = $0 })) {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            ForEach(done.prefix(allDone ? done.count : 30)) { TaskRow(task: $0) }
                            ShowAllButton(total: done.count, limit: 30, noun: "completadas", showAll: $allDone)
                        }.padding(.top, 6)
                    } label: { Text("Completadas (\(done.count))") }
                }
            }
            .padding(24)
            .readableWidth()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if selecting { SelectionBar(tasks: chosen, all: open, picked: $picked) { selecting = false; picked = [:] } }
        }
        .navigationTitle("Tareas")
    }

    private func section(_ title: String, _ items: [TaskItem]) -> some View {
        LazyVStack(alignment: .leading, spacing: 8) {
            Text("\(title) (\(items.count))").font(.headline).foregroundStyle(title == "Vencidas" ? Brand.bad : .primary)
            ForEach(items) { t in
                if selecting {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Toggle("", isOn: Binding(get: { isPicked(t) }, set: { picked[t.id] = $0 ? t : nil }))
                            .toggleStyle(.checkbox).labelsHidden().accessibilityLabel("Seleccionar \(t.text)")
                        TaskRow(task: t).draggable(t.id)
                    }
                } else { TaskRow(task: t).draggable(t.id) }
            }
        }
    }

    private var filterPicker: some View {
        let overdue = store.tasks.filter { !$0.done && ($0.due.map { $0 < DayKey.today() } ?? false) }.count
        return Picker("", selection: $filter) { ForEach(Filter.allCases) { Text($0 == .vencidas && overdue > 0 ? "Vencidas (\(overdue))" : $0.rawValue).tag($0) } }
            // Su ancho real: desde macOS 27 cada pestaña mide lo que la más larga («Vencidas (12)»), y con un ancho fijo se cortaba.
            .pickerStyle(.segmented).labelsHidden().fixedSize()
    }

    private var searchRow: some View {
        HStack {
            TextField("Buscar tarea o nota", text: $search).frame(width: 220)
            Toggle("Agrupar por nota", isOn: $byNote).toggleStyle(.checkbox).fixedSize()
            Button(selecting ? "Dejar de seleccionar" : "Seleccionar") { selecting.toggle(); picked = [:] }.fixedSize()
                .help("Marca varias tareas para cambiarlas de una vez")
            InfoButton(text: "Se leen de todas tus notas (líneas “- [ ] texto 📅 fecha”). Arrastra una tarea a las etiquetas de fecha para cambiársela, o pulsa «Seleccionar» para cambiar varias. Con el botón derecho, «Añadir subtarea». Pasa el ratón por una tarea para aplazarla o editarla; el nombre de la nota abre esa nota.")
        }
    }

    private var emptyText: String {
        if !search.isEmpty { return "Ninguna tarea pendiente contiene «\(search)»." }
        switch filter {
        case .todas: return "No hay tareas pendientes. Escribe una arriba o apúntala en cualquier nota como «- [ ] texto»."
        case .hoy: return "Nada para hoy. Arrastra aquí arriba, a «Hoy», lo que quieras hacer."
        case .semana: return "Nada en los próximos 7 días."
        case .vencidas: return "Nada vencido."
        case .sinFecha: return "Todas las tareas tienen fecha."
        }
    }

    /// Arrastrar una tarea a una de estas etiquetas le cambia la fecha (o se la quita).
    private func dropTargets(_ chosen: [TaskItem]) -> some View {
        HStack(spacing: 6) {
            Text("Arrastra una tarea a:").font(.caption).foregroundStyle(.secondary)
            ForEach(QuickDays.targets(), id: \.0) { DropChip(title: $0.0, day: $0.1, chosen: chosen) }
        }
    }
}

/// Los días a los que se manda una tarea con un clic, en Tareas y en el editor de notas.
enum QuickDays {
    static func targets(today: Date = DayKey.today()) -> [(String, Date?)] {
        let monday = DayKey.nextMonday(after: today)
        let (tomorrow, week) = (DayKey.adding(days: 1, to: today), DayKey.adding(days: 7, to: today))
        // El domingo «el lunes» es mañana y el lunes es «en una semana»: entonces no se repite.
        return [("Hoy", today), ("Mañana", tomorrow)] + (monday == tomorrow || monday == week ? [] : [("El lunes", monday)])
            + [("En una semana", week), ("Sin fecha", nil)]
    }
}

/// Lo que se puede hacer con las tareas marcadas. Cada acción es un solo deshacer (⌥⌘Z).
private struct SelectionBar: View {
    @Environment(Store.self) private var store
    /// Las marcadas que se ven: con un filtro puesto, las que esconde no se tocan.
    let tasks: [TaskItem]
    let all: [TaskItem]
    @Binding var picked: [String: TaskItem]
    let close: () -> Void
    @State private var confirmDelete = false
    @State private var choosingDay = false
    @State private var day = DayKey.today()

    var body: some View {
        HStack(spacing: 10) {
            Text(tasks.isEmpty ? "Marca las tareas" : plural(tasks.count, "seleccionada", "seleccionadas")).monospacedDigit().fixedSize()
            Button(tasks.count == all.count && !all.isEmpty ? "Ninguna" : "Todas") {
                picked = tasks.count == all.count ? [:] : Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            }.buttonStyle(.accentLink).disabled(all.isEmpty)
            Spacer(minLength: 0)
            Group {
                Menu("Fecha") {
                    ForEach(QuickDays.targets(), id: \.0) { t in Button(t.0) { run { store.reschedule($0, to: t.1) } } }
                    Divider()
                    Button("Elegir día…") { day = DayKey.today(); choosingDay = true }
                }
                .popover(isPresented: $choosingDay) {
                    VStack(alignment: .trailing) {
                        DatePicker("", selection: $day, displayedComponents: .date).datePickerStyle(.graphical).labelsHidden()
                        Button("Cambiar") { choosingDay = false; run { store.reschedule($0, to: DayKey.calendar().startOfDay(for: day)) } }.buttonStyle(.borderedProminent)
                    }.padding(12)
                }
                Menu("Prioridad") {
                    ForEach([(3, "Alta"), (2, "Media"), (1, "Baja"), (0, "Ninguna")], id: \.0) { p, name in
                        Button(name) { run { store.changeTasks($0) { Edit.updateTask($0, task: $1, newText: $1.text, due: $1.due, priority: p) } } }
                    }
                }
                Button("Completar") { run { store.changeTasks($0) { Edit.complete($0, task: $1) } } }
                if confirmDelete { Button("Eliminar \(tasks.count)", role: .destructive) { run { store.changeTasks($0) { Edit.deleteTask($0, task: $1) } } } }
                else { Button("Eliminar…") { confirmDelete = true } }
            }.fixedSize().disabled(tasks.isEmpty)
            Button("Listo", action: close).keyboardShortcut(.cancelAction).fixedSize()
        }
        .padding(.horizontal, 24).padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        // «Confirmar» era para las que había marcadas entonces.
        .onChange(of: tasks.map(\.id)) { confirmDelete = false }
    }

    private func run(_ action: ([TaskItem]) -> Void) {
        action(tasks)
        picked = [:]
        confirmDelete = false
    }
}

/// Etiqueta de fecha de Tareas: se ilumina al pasar una tarea por encima y, al soltarla, se la pone (o le quita la fecha).
private struct DropChip: View {
    @Environment(Store.self) private var store
    let title: String
    let day: Date?
    /// Las marcadas: arrastrar una de ellas las lleva a todas.
    var chosen: [TaskItem] = []
    @State private var targeted = false

    var body: some View {
        Text(title).font(.caption.weight(.medium))
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(targeted ? Brand.accent.opacity(0.3) : Color.primary.opacity(0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(targeted ? Brand.accent : Color.clear))
            .dropDestination(for: String.self) { ids, _ in
                guard let t = store.tasks.first(where: { ids.contains($0.id) && !$0.done }) else { return false }
                if chosen.count > 1, chosen.contains(where: { $0.id == t.id }) { store.reschedule(chosen, to: day) }
                else if let day { store.reschedule(t, to: day) } else { store.unschedule(t) }
                return true
            } isTargeted: { targeted = $0 }
    }
}
