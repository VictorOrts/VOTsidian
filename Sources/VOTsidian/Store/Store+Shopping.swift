import Foundation

// MARK: - Lista de la compra y órdenes rápidas

extension Store {
    var shoppingItems: [ShoppingItem] { Shopping.parse(read(Shopping.file)) }
    var shoppingExists: Bool { FileManager.default.fileExists(atPath: url(Shopping.file).path) }

    func ensureShoppingList() {
        if !shoppingExists { writeNote(Shopping.file, text: Shopping.template) }
    }

    /// Añade artículos cada uno a su sección (la de otro artículo parecido o su pasillo), en un solo deshacer. Devuelve lo
    /// añadido por sección.
    @discardableResult
    func addShoppingSorted(_ items: [String]) -> [(category: String, count: Int)] {
        let list = shoppingItems, groups = Shopping.fromMenu(read(WeeklyMenu.file))
        var order: [String] = [], byCategory: [String: [String]] = [:]
        for item in Shopping.split(items) {
            let c = WeeklyMenu.category(for: item, groups: groups, list: list)
            if byCategory[c] == nil { order.append(c) }
            byCategory[c, default: []].append(item)
        }
        var out: [(category: String, count: Int)] = []
        grouped {
            for c in order {
                let n = addShopping(byCategory[c] ?? [], category: c)
                if n > 0 { out.append((c, n)) }
            }
        }
        return out
    }

    /// `rebuy`: lo que ya estaba comprado vuelve a quedar pendiente. Al completar la lista desde el menú, no: se acaba de comprar.
    @discardableResult
    func addShopping(_ items: [String], category: String, rebuy: Bool = true) -> Int {
        ensureShoppingList()
        var added = 0
        edit(Shopping.file) { text in
            let r = Shopping.addItems(text, items: items, category: category, rebuy: rebuy)
            added = r.added
            return r.added > 0 ? r.text : nil
        }
        return added
    }

    func toggleShopping(_ item: ShoppingItem) { edit(Shopping.file) { Edit.toggleCheckbox($0, line: item.line, expect: item.raw, completion: false) } }
    func deleteShopping(_ item: ShoppingItem) { edit(Shopping.file) { Edit.deleteLine($0, raw: item.raw, hint: item.line) } }
    func clearBought() { edit(Shopping.file) { Shopping.clearDone($0) } }
    func uncheckShopping() { edit(Shopping.file) { Shopping.uncheckAll($0) } }

    /// Lo que pide el menú de la semana (tabla «Menú semanal» de Menú y compra), con si ya está en la lista.
    var menuNeeds: [MenuNeed] { WeeklyMenu.needs(read(WeeklyMenu.file), list: shoppingItems) }

    /// Completa la lista con Menú y compra: lo que falte de su sección «Lista de la compra» y los ingredientes de los platos del
    /// menú semanal que no estén ya. Todo se deshace de una vez. Devuelve cuántos artículos añadió.
    @discardableResult
    func generateShoppingFromMenu() -> Int {
        let menu = read(WeeklyMenu.file)
        let groups = Shopping.fromMenu(menu)
        var total = 0
        grouped {
            for g in groups { total += addShopping(g.items, category: g.category, rebuy: false) }
            // Después de los básicos: lo que ya cubren («Pechuga de pollo y pavo» cubre «Pavo») no se repite.
            let missing = WeeklyMenu.needs(menu, list: shoppingItems).filter { !$0.covered }
            var sections: [String] = []
            for n in missing where !sections.contains(n.category) { sections.append(n.category) }
            for c in sections { total += addShopping(missing.filter { $0.category == c }.map(\.name), category: c, rebuy: false) }
        }
        return total
    }

    /// Cambia un plato del menú de la semana desde Compra.
    func setDish(line: Int, day: String, column: Int, dish: String) {
        edit(WeeklyMenu.file) { WeeklyMenu.setDish($0, line: line, day: day, column: column, dish: dish) }
    }

    /// Crea la nota Menú y compra con la tabla de la semana vacía.
    func createMenu() {
        guard !exists(WeeklyMenu.file) else { return }
        writeNote(WeeklyMenu.file, text: WeeklyMenu.template)
    }

    /// Apunta medidas de un día y marca las tareas que las pedían, en un solo deshacer.
    func addMeasures(date: Date, values: [String: Double], note: String = "") {
        grouped {
            if edit(Measures.file, { Measures.add($0, date: date, values: values, note: note) }) {
                completeTasks(asking: { $0.field.map { values[$0] != nil } ?? false }, on: date)
            }
        }
    }

    /// Ejecuta una orden rápida y devuelve el mensaje de confirmación.
    @discardableResult
    func run(_ c: QuickCommand) -> String {
        /// Lo que no se pudo hacer se queda también en el aviso de arriba: ⌘K se cierra y no enseña la respuesta.
        func fail(_ text: String) -> String { message = text; return text }
        switch c {
        case .weight(let kg, let d): addWeight(date: d, kg: kg, note: "")
        case .sleep(let h, let d): setDiaryValue(d, "sueno_h", h)
        case .injection(let d): injectToday(date: d)
        case .task(let p): return addTask(p)
        case .idea(let t): addIdea(t)
        case .diary(let t): appendToDiary(DayKey.today(), text: t)
        case .appointment(let t, let d, let h): addAppointment(t, date: d, time: h)
        case .measure(let field, let v, let d):
            let (table, _) = Measures.parse(read(Measures.file))
            guard table?.col(field) != nil else { return fail("Activa primero las medidas en Peso.") }
            addMeasures(date: d, values: [field: v])
        case .renta(let r): addRenta(r)
        case .shopping(let items):
            let n = addShoppingSorted(items).reduce(0) { $0 + $1.count }
            return n == 0 ? "Ya estaba en la lista de la compra." : "Añadido a la lista de la compra (\(n))."
        }
        return c.summary
    }
}
