import Foundation
import Testing
@testable import VOTsidian

// MARK: - Menú semanal → lista de la compra

private let menu = """
---
tipo: menu
---

# 🍽️ Menú y compra

## 📆 Menú semanal
| Día | Comida | Cena |
| :-- | :----- | :--- |
| Lunes | Pollo + patata + pepino, tomate y maíz + YoPRO natural con arándanos | Salmón fresco + cottage + verduras |
| Martes | Pavo + batata + ensalada | 2 huevos + 150–200 g de claras + tomate |
| Miércoles | Pollo o pavo + patatas + melocotón | Comer fuera |
| Jueves | 200 g de pollo + batata + sandía | — |

## 🛒 Lista de la compra
- **Proteína:** pechuga de pollo y pavo, salmón fresco y ahumado, huevos, claras, queso cottage, YoPRO.
- **Verdura y fruta:** tomate, pepino, ensalada, melocotones, sandía, arándanos.
"""

@Test func menuDishesSplitIntoIngredients() {
    #expect(WeeklyMenu.ingredients(of: "Pollo + patata + pepino, tomate y maíz + YoPRO natural con arándanos")
            == ["Pollo", "Patata", "Pepino", "Tomate", "Maíz", "YoPRO natural", "Arándanos"])
    #expect(WeeklyMenu.ingredients(of: "2 huevos + 150–200 g de claras + 50 g de salmón ahumado") == ["Huevos", "Claras", "Salmón ahumado"])
    #expect(WeeklyMenu.ingredients(of: "Pollo o pavo") == ["Pollo", "Pavo"])
    #expect(WeeklyMenu.ingredients(of: "Salmón (al horno) + verdura, sin aceite") == ["Salmón", "Verdura"])
    #expect(WeeklyMenu.ingredients(of: "[[Lentejas|lentejas]] con chorizo") == ["Lentejas", "Chorizo"])
    let dishes = WeeklyMenu.dishes(menu)
    #expect(dishes.count == 6)   // «Comer fuera» y «—» no son platos
    #expect(dishes.first == MenuDish(day: "Lunes", meal: "Comida", dish: "Pollo + patata + pepino, tomate y maíz + YoPRO natural con arándanos"))
}

@Test func menuNamesCompareInSingularAndPlural() {
    #expect(WeeklyMenu.covers("Pechuga de pollo y pavo", "Pavo"))
    #expect(WeeklyMenu.covers("Melocotones", "melocotón") && WeeklyMenu.covers("Nueces", "nuez") && WeeklyMenu.covers("Patatas", "patata"))
    #expect(!WeeklyMenu.covers("YoPRO", "YoPRO de fresa") && !WeeklyMenu.covers("Sal", "Salmón"))
    #expect(WeeklyMenu.key("Patatas") == WeeklyMenu.key("patata") && WeeklyMenu.key("Tomates") == WeeklyMenu.key("tomate"))
    #expect(WeeklyMenu.aisle("Salmón") == "Carne y pescado" && WeeklyMenu.aisle("Atún al natural") == "Despensa"
            && WeeklyMenu.aisle("YoPRO de fresa") == "Lácteos y huevos" && WeeklyMenu.aisle("Velas") == nil)
}

@Test func menuNeedsCountMealsAndKnowWhatIsListed() {
    let list = Shopping.parse("## Proteína\n- [ ] Huevos\n- [x] Pechuga de pollo\n\n## Verdura y fruta\n- [ ] Tomate\n")
    let needs = WeeklyMenu.needs(menu, list: list)
    let byName = Dictionary(uniqueKeysWithValues: needs.map { ($0.name, $0) })
    #expect(needs.first?.name == "Pollo" && byName["Pollo"]?.count == 3 && byName["Pollo"]?.covered == true)   // comprado también cuenta
    #expect(byName["Patata"]?.count == 2 && byName["Patata"]?.covered == false)                          // «patatas» es la misma
    #expect(byName["Tomate"]?.covered == true && byName["Huevos"]?.covered == true)
    // sección: la del grupo de la nota que comparte palabra; si no, la de la lista; si no, «Otros» (la lista no usa pasillos)
    #expect(byName["Pavo"]?.category == "Proteína" && byName["Verduras"]?.category == "Verdura y fruta" && byName["Batata"]?.category == "Otros")
    // con una lista por pasillos, el pasillo
    let aisles = WeeklyMenu.needs(menu.replacingOccurrences(of: "## 🛒 Lista de la compra", with: "## Otra"), list: Shopping.parse(Shopping.template))
    #expect(aisles.first { $0.name == "Batata" }?.category == "Fruta y verdura")
    #expect(WeeklyMenu.needs("# Sin menú\n", list: []).isEmpty)
}

@MainActor @Test func completeShoppingFromMenuAddsWhatIsMissingOnce() throws {
    let store = Store(root: try syntheticVault())
    try menu.write(to: store.url(WeeklyMenu.file), atomically: true, encoding: .utf8)
    store.reload()
    let n = store.generateShoppingFromMenu()
    let names = Set(store.shoppingItems.map { MD.fold($0.text) })
    #expect(n == store.shoppingItems.count && n > 0)
    #expect(names.contains("pechuga de pollo y pavo") && names.contains("patata") && names.contains("yopro natural"))
    #expect(!names.contains("pollo") && !names.contains("pavo") && !names.contains("tomate frito"))   // los básicos ya lo cubren
    let allCovered = store.menuNeeds.allSatisfy(\.covered)
    #expect(allCovered)
    #expect(store.generateShoppingFromMenu() == 0)   // ya no falta nada
    store.undo()
    store.undo()
    #expect(!store.shoppingExists || store.shoppingItems.isEmpty)   // se deshace de una vez
}

@MainActor @Test func createMenuWritesTheWeekTable() throws {
    let store = Store(root: try syntheticVault())
    store.createMenu()
    let dishes = WeeklyMenu.dishes(store.read(WeeklyMenu.file))
    #expect(store.exists(WeeklyMenu.file) && dishes.isEmpty)   // tabla vacía: aún no hay platos
    #expect(Parse.tables(store.read(WeeklyMenu.file)).first?.rows.count == 7)
}

// MARK: - Editar el menú y secciones automáticas

@Test func aDishIsWrittenInItsCellAndRemembered() throws {
    let t = try #require(WeeklyMenu.table(menu))
    let row = t.table.rows[1]                                             // martes
    let out = try #require(WeeklyMenu.setDish(menu, line: row.line, day: "Martes", column: 2, dish: " Merluza | [[Salsa]]\ncon patata "))
    let dish = WeeklyMenu.dishes(out).first { $0.day == "Martes" && $0.meal == "Cena" }?.dish
    #expect(dish == "Merluza | [[Salsa]] con patata")                     // ni la barra ni el salto parten la fila
    #expect(WeeklyMenu.dishes(out).count == WeeklyMenu.dishes(menu).count)
    // el nuevo y el que había quedan guardados, y el resto de la nota, igual
    #expect(WeeklyMenu.savedDishes(out) == ["2 huevos + 150–200 g de claras + tomate", "Merluza | [[Salsa]] con patata"])
    #expect(Shopping.fromMenu(out).map(\.category) == ["Proteína", "Verdura y fruta"] && Shopping.fromMenu(out).map(\.items) == Shopping.fromMenu(menu).map(\.items))
    // quitarlo lo conserva como sugerencia, sin repetirlo
    let empty = try #require(WeeklyMenu.setDish(out, line: row.line, day: "Martes", column: 2, dish: ""))
    #expect(WeeklyMenu.savedDishes(empty) == WeeklyMenu.savedDishes(out) && WeeklyMenu.dishes(empty).count == 5)
    #expect(WeeklyMenu.suggestions(empty, typed: "MERL patata") == ["Merluza | [[Salsa]] con patata"])
    #expect(WeeklyMenu.suggestions(empty, typed: "").first == "Merluza | [[Salsa]] con patata" && WeeklyMenu.suggestions(empty, typed: "", limit: 3).count == 3)
    // «libre» no es un plato que recordar
    let free = try #require(WeeklyMenu.setDish(menu, line: t.table.rows[2].line, day: "Miércoles", column: 2, dish: "Libre"))
    #expect(WeeklyMenu.savedDishes(free).isEmpty)
}

@Test func aDishNeverGoesToAnotherDay() throws {
    let t = try #require(WeeklyMenu.table(menu))
    // la nota cambió y la línea es otra: se busca el día; si no está, no se toca
    let moved = "Una línea más\n" + menu
    let out = try #require(WeeklyMenu.setDish(moved, line: t.table.rows[0].line, day: "Lunes", column: 1, dish: "Sopa"))
    #expect(WeeklyMenu.dishes(out).first == MenuDish(day: "Lunes", meal: "Comida", dish: "Sopa"))
    #expect(WeeklyMenu.setDish(menu, line: t.table.rows[0].line, day: "Domingo", column: 1, dish: "Sopa") == nil)
    #expect(WeeklyMenu.setDish(menu, line: t.table.rows[0].line, day: "Lunes", column: 0, dish: "Sopa") == nil)
    #expect(WeeklyMenu.setDish(menu, line: t.table.rows[0].line, day: "Lunes", column: 9, dish: "Sopa") == nil)
    #expect(WeeklyMenu.setDish("# Nada\n", line: 0, day: "Lunes", column: 1, dish: "Sopa") == nil)
}

@MainActor @Test func shoppingItemsFindTheirSection() throws {
    let store = Store(root: try syntheticVault())
    let added = store.addShoppingSorted(["leche", "pan", "pasta de dientes", "papel higiénico\n- tomates", "velas"])
    let by = Dictionary(uniqueKeysWithValues: store.shoppingItems.map { ($0.text, $0.category) })
    #expect(by == ["Leche": "Lácteos y huevos", "Pan": "Despensa", "Pasta de dientes": "Higiene", "Papel higiénico": "Limpieza y hogar",
                   "Tomates": "Fruta y verdura", "Velas": "Otros"])
    #expect(added.reduce(0) { $0 + $1.count } == 6 && store.addShoppingSorted(["Leche"]).isEmpty)
    // donde lo pusiste tú manda, y lo que quedó en «Otros» no arrastra a lo parecido
    let list = [ShoppingItem(line: 0, raw: "", text: "Leche", done: false, category: "Desayuno"), ShoppingItem(line: 1, raw: "", text: "Pan", done: false, category: "Otros")]
    #expect(WeeklyMenu.category(for: "leches", groups: [], list: list) == "Desayuno")
    #expect(WeeklyMenu.category(for: "Pan de molde", groups: [], list: [list[1]]) == "Otros")
    #expect(WeeklyMenu.category(for: "Pan de molde", groups: [], list: Shopping.parse("## Bebidas\n- [ ] Agua\n## Otros\n- [ ] Pan\n")) == "Despensa")
}
