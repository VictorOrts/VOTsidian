import SwiftUI

struct CompraView: View {
    @Environment(Store.self) private var store
    @State private var text = ""
    /// Vacía: cada artículo va solo a su sección.
    @State private var category = ""
    @State private var message = ""

    var body: some View {
        let _ = BodyCounter.hit("CompraView")
        let items = store.shoppingItems
        let pending = items.filter { !$0.done }.count
        var order: [String] = []
        for i in items where !order.contains(i.category) { order.append(i.category) }
        let categories = Array(Set(Shopping.defaultCategories + order)).sorted { (Shopping.defaultCategories.firstIndex(of: $0) ?? 99, $0) < (Shopping.defaultCategories.firstIndex(of: $1) ?? 99, $1) }

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TileRow {
                    Tile(title: "Por comprar", value: "\(pending)", tint: pending > 0 ? nil : Brand.accent)
                    Tile(title: "Comprado", value: "\(items.count - pending)", tint: Brand.accent)
                    Tile(title: "Artículos", value: "\(items.count)", note: "\(order.count) \(order.count == 1 ? "sección" : "secciones")")
                }
                if pending < items.count { ProgressView(value: Double(items.count - pending), total: Double(items.count)).tint(Brand.accent) }

                Card(title: "Añadir", icon: "plus.circle", info: "En «Automática», cada artículo va a su sección; elige una para mandarlos todos ahí. También desde ⌘K: «compra leche, huevos». Los artículos no cuentan como tareas.") {
                    HStack {
                        TextField("Qué hace falta (varios separados por comas)", text: $text).onSubmit(add)
                        ChoiceMenu(options: [""] + categories, current: category, width: 150, emptyLabel: "Automática") { category = $0 }
                        Button("Añadir", action: add).buttonStyle(.borderedProminent).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    HStack {
                        Button(action: complete) { Label("Completar con el menú", systemImage: "wand.and.stars") }
                            .help("Añade lo que falte de la «Lista de la compra» de Menú y compra y los ingredientes de los platos de la semana")
                            .disabled(store.read(WeeklyMenu.file).isEmpty)   // sin la nota no hay nada que completar
                        Button("Vaciar comprados") { store.clearBought() }.disabled(items.allSatisfy { !$0.done })
                        Button("Desmarcar todo") { store.uncheckShopping() }.disabled(items.allSatisfy { !$0.done })
                        if !message.isEmpty { Text(message).font(.callout).foregroundStyle(.secondary) }
                    }.controlSize(.small)
                }

                MenuCard(complete: complete)

                if items.isEmpty {
                    ContentUnavailableView("Lista vacía", systemImage: "cart",
                                           description: Text("Añade artículos arriba o complétala con el menú de la semana."))
                }
                ForEach(order, id: \.self) { cat in
                    let list = items.filter { $0.category == cat }
                    Card(title: "\(cat) · \(list.filter { !$0.done }.count)", icon: "cart") {
                        ForEach(list) { it in
                            HStack(spacing: 10) {
                                Button { store.toggleShopping(it) } label: { Image(systemName: it.done ? "checkmark.circle.fill" : "circle").accessibilityLabel(it.done ? "Marcar como pendiente" : "Marcar como comprado").foregroundStyle(it.done ? Brand.good : Brand.accent) }
                                    .buttonStyle(.plain)
                                Text(it.text).strikethrough(it.done).foregroundStyle(it.done ? .secondary : .primary)
                                Spacer()
                                Button { store.deleteShopping(it) } label: { Image(systemName: "minus.circle").accessibilityLabel("Quitar") }.buttonStyle(.borderless).foregroundStyle(.secondary).help("Quitar")
                            }
                        }
                    }
                }
                if store.shoppingExists { Button("Editar la nota completa") { store.pendingNote = Shopping.file }.buttonStyle(.accentLink) }
            }
            .padding(24)
            .readableWidth()
        }
        .navigationTitle("Compra")
    }

    private func complete() {
        let n = store.generateShoppingFromMenu()
        message = n == 0 ? "No falta nada del menú." : "Añadidos \(n) \(n == 1 ? "artículo" : "artículos") del menú."
    }

    private func add() {
        let items = text.replacingOccurrences(of: " y ", with: ",").split(separator: ",").map { String($0) }
        if category.isEmpty {
            let added = store.addShoppingSorted(items)
            message = added.isEmpty ? "Ya estaba en la lista." : "Añadido a " + added.map { $0.count > 1 ? "\($0.category) (\($0.count))" : $0.category }.joined(separator: ", ") + "."
        } else {
            let n = store.addShopping(items, category: category)
            message = n == 0 ? "Ya estaba en la lista." : "Añadido (\(n))."
        }
        text = ""
    }
}

/// El menú de la semana (tabla de Menú y compra) y lo que pide: cada ingrediente con en cuántas comidas sale y si ya está en la
/// lista. Vista aparte: lee la nota del menú, y escribir en el campo de añadir no la repinta.
private struct MenuCard: View {
    @Environment(Store.self) private var store
    let complete: () -> Void
    @AppStorage("menuWeekOpen") private var showWeek = true

    var body: some View {
        let _ = BodyCounter.hit("MenuCard")
        let menu = store.read(WeeklyMenu.file)
        let dishes = WeeklyMenu.dishes(menu)
        let needs = WeeklyMenu.needs(menu, list: store.shoppingItems)
        let missing = needs.filter { !$0.covered }
        Card(title: "Menú de la semana", icon: "fork.knife",
             info: "Sale de la tabla «Menú semanal» de la nota Menú y compra (Día | Comida | Cena). Cada plato se parte en ingredientes: «Pollo + patata + pepino, tomate y maíz». Pulsa un hueco para escribir o cambiar un plato; los que ya has usado salen debajo. Lo que ya está en la lista, aunque esté comprado o con otro nombre («Pechuga de pollo y pavo» cubre «Pavo»), no se repite.") {
            if !store.exists(WeeklyMenu.file) {
                EmptyNote("Aún no tienes la nota Menú y compra.", icon: "fork.knife")
                Button("Crear el menú") { store.createMenu() }.controlSize(.small)
            } else if WeeklyMenu.table(menu) == nil {
                EmptyNote("La nota no tiene la tabla «Menú semanal» (Día | Comida | Cena).", icon: "fork.knife")
                Button("Abrir la nota") { store.pendingNote = WeeklyMenu.file }.controlSize(.small)
            } else {
                if dishes.isEmpty { EmptyNote("Pulsa un hueco y escribe el plato con sus ingredientes: «Pollo + patata + ensalada».", icon: "fork.knife") }
                else { needsList(needs, missing: missing) }
                HStack {
                    Button(action: complete) { Label("Completar la lista", systemImage: "cart.badge.plus") }
                        .buttonStyle(.borderedProminent).disabled(missing.isEmpty && Shopping.fromMenu(menu).isEmpty)
                    Button(showWeek ? "Ocultar la semana" : "Ver la semana") { withAnimation(.snappy) { showWeek.toggle() } }
                    Spacer()
                    Button("Abrir la nota") { store.pendingNote = WeeklyMenu.file }.buttonStyle(.accentLink)
                }.controlSize(.small)
                if showWeek || dishes.isEmpty { MenuWeekGrid(menu: menu) }
            }
        }
    }

    @ViewBuilder private func needsList(_ needs: [MenuNeed], missing: [MenuNeed]) -> some View {
        Text(missing.isEmpty ? "Todo lo del menú está en la lista." : "Faltan \(missing.count) de \(needs.count) ingredientes.")
            .font(.callout).foregroundStyle(.secondary)
        FlowLayout(spacing: 5) {
            ForEach(needs) { n in
                HStack(spacing: 4) {
                    Image(systemName: n.covered ? "checkmark" : "plus").font(.caption2.weight(.bold))
                    Text(n.name).fontWeight(n.covered ? .regular : .medium)
                    if n.count > 1 { Text("×\(n.count)").foregroundStyle(.secondary).monospacedDigit() }
                }
                .font(.caption).lineLimit(1)
                .foregroundStyle(n.covered ? .secondary : .primary)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background((n.covered ? Color.primary.opacity(0.05) : Brand.accent.opacity(0.15)), in: RoundedRectangle(cornerRadius: Brand.radiusSmall))
                .help(n.covered ? "Ya en la lista" : "Iría a «\(n.category)»")
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// La semana en una rejilla que se edita: un día por fila y una columna por comida. Un clic en un hueco abre el campo, con los
/// platos ya usados debajo. Intro guarda y pasa al hueco siguiente; Esc lo deja como estaba.
private struct MenuWeekGrid: View {
    /// Por fila y no por línea: guardar un plato puede mover las líneas de la nota.
    private struct Slot: Hashable { var row: Int; var day: String; var column: Int }

    @Environment(Store.self) private var store
    let menu: String
    @State private var editing: Slot?
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        if let (table, dayCol) = WeeklyMenu.table(menu) {
            let columns = table.header.indices.filter { $0 != dayCol }
            Grid(alignment: .topLeading, horizontalSpacing: 10, verticalSpacing: 4) {
                GridRow {
                    Text("")
                    ForEach(columns, id: \.self) { Text(table.header[$0]).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 6) }
                }
                ForEach(Array(table.rows.enumerated()), id: \.offset) { i, row in
                    let day = dayCol < row.cells.count ? row.cells[dayCol] : ""
                    GridRow {
                        Text(day).font(.callout.weight(.medium)).padding(.vertical, 5)
                        ForEach(columns, id: \.self) { c in
                            cell(Slot(row: i, day: day, column: c), dish: c < row.cells.count ? row.cells[c] : "", meal: table.header[c])
                        }
                    }
                    if let e = editing, e.row == i { suggestions(e, span: columns.count) }
                }
            }
            .padding(.top, 4)
            // Al salir de la pantalla a medio escribir, lo escrito se guarda.
            .onDisappear { commit() }
        }
    }

    @ViewBuilder private func cell(_ slot: Slot, dish: String, meal: String) -> some View {
        if editing == slot {
            TextField("Pollo + patata + ensalada", text: $draft)
                .focused($focused)
                .onSubmit { let next = following(slot); commit(); if let next { start(next.slot, next.dish) } }
                .onExitCommand { editing = nil }
                .onChange(of: focused) { if !focused, editing == slot { commit() } }
                .onAppear { focused = true }
                .frame(maxWidth: .infinity)
        } else {
            Button { commit(); start(slot, dish) } label: {
                Text(dish.isEmpty ? "Añadir" : dish).font(.callout).foregroundStyle(dish.isEmpty ? .tertiary : .primary)
                    .lineLimit(3).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6).padding(.vertical, 5)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Brand.radiusSmall))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(slot.day), \(meal)").accessibilityValue(dish.isEmpty ? "vacío" : dish)
        }
    }

    /// Debajo de la fila que se edita, para que no tape nada.
    @ViewBuilder private func suggestions(_ slot: Slot, span: Int) -> some View {
        let list = WeeklyMenu.suggestions(menu, typed: draft)
        if !list.isEmpty {
            GridRow {
                Text("")
                FlowLayout(spacing: 5) {
                    ForEach(list, id: \.self) { d in
                        Button { editing = slot; draft = d; commit() } label: {
                            Text(d).font(.caption).lineLimit(1).frame(maxWidth: 260)
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Brand.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: Brand.radiusSmall))
                        }.buttonStyle(.plain).help(d)
                    }
                }.gridCellColumns(span)
            }
        }
    }

    private func start(_ slot: Slot, _ dish: String) { draft = dish; editing = slot; focused = true }

    /// Guarda lo escrito y cierra el campo. `setDish` no escribe si no cambió nada.
    private func commit() {
        guard let e = editing else { return }
        editing = nil
        guard let rows = WeeklyMenu.table(store.read(WeeklyMenu.file))?.table.rows, rows.indices.contains(e.row) else { return }
        store.setDish(line: rows[e.row].line, day: e.day, column: e.column, dish: draft)
    }

    /// El hueco de al lado o, al final de la fila, el primero del día siguiente.
    private func following(_ slot: Slot) -> (slot: Slot, dish: String)? {
        guard let (table, dayCol) = WeeklyMenu.table(menu) else { return nil }
        let slots = table.rows.enumerated().flatMap { i, r in
            table.header.indices.filter { $0 != dayCol }.map { c in
                (slot: Slot(row: i, day: dayCol < r.cells.count ? r.cells[dayCol] : "", column: c), dish: c < r.cells.count ? r.cells[c] : "")
            }
        }
        guard let i = slots.firstIndex(where: { $0.slot == slot }), i + 1 < slots.count else { return nil }
        return slots[i + 1]
    }
}
