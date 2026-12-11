import Foundation

// MARK: - Reservas: repartir entre los meses los cargos de cada varios meses (IBI, renta, seguro anual…)

/// Lo apartado para un cargo que no es de cada mes. Las aportaciones son movimientos normales de la nota del mes, en una
/// partida de ahorro y con la nota `reserva: IBI`; nada se guarda aparte. Lo apartado es lo aportado menos lo pagado de
/// ese cargo desde la primera aportación.
struct ReserveEntry: Identifiable, Equatable {
    var line: BudgetLine
    /// Total aportado desde siempre.
    var contributed: Double
    /// Lo pagado de este cargo desde la primera aportación (sale de lo apartado).
    var spent: Double
    /// Mes en que hay que tenerlo (AAAA-MM). Si este mes ya se pagó, el siguiente.
    var due: String
    /// Meses enteros que quedan para aportar antes de ese mes (0 si toca este mes).
    var monthsLeft: Int
    var id: Int { line.id }

    var balance: Double { max(0, contributed - spent) }
    /// Lo que falta para cubrir el cargo.
    var missing: Double { max(0, line.amount - balance) }
    /// Lo que conviene apartar este mes para llegar justo: lo que falta entre los meses que quedan.
    var perMonth: Double { missing / Double(max(monthsLeft, 1)) }
    var isCovered: Bool { line.amount > 0 && missing < 0.005 }
    var hasStarted: Bool { contributed > 0 }
    var progress: Double { line.amount > 0 ? min(1, balance / line.amount) : 0 }
}

enum ReserveFund {
    static let prefix = "reserva:"

    /// Nota del movimiento de una aportación.
    static func note(for name: String) -> String { "\(prefix) \(name)" }

    /// Nombre del cargo al que va un movimiento si es una aportación (plegado); `nil` si no lo es.
    static func target(ofNote note: String) -> String? {
        let folded = MD.fold(note).trimmingCharacters(in: .whitespaces)
        guard folded.hasPrefix(prefix) else { return nil }
        let name = folded.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// Un cargo por cada partida de cada varios meses con importe, ordenado por el mes en que toca.
    /// `history` son las notas de todos los meses (incluida la del mes actual, `current`, que da las partidas).
    static func entries(current b: Budget, history: [Budget]) -> [ReserveEntry] {
        guard let now = BudgetLine.monthIndex(b.month) else { return [] }
        let all = history.contains { $0.month == b.month } ? history : history + [b]
        let moves = all.flatMap(\.moves)
        let out: [ReserveEntry] = b.lines.filter { $0.every > 1 && $0.amount > 0 }.map { l in
            let key = MD.fold(l.name)
            let given = moves.filter { target(ofNote: $0.note) == key }
            let contributed = given.reduce(0) { $0 + $1.amount }
            let first = given.map(\.date).min()
            let spent = first.map { f in moves.filter { $0.key == key && target(ofNote: $0.note) == nil && $0.date >= f }.reduce(0) { $0 + $1.amount } } ?? 0
            var due = l.nextDue(from: b.month)
            // Si ya se pagó este mes, lo que importa es el siguiente.
            if due == b.month, b.real(l) > 0, let m = BudgetLine.monthIndex(due) { due = BudgetLine.month(m + l.every) }
            let left = (BudgetLine.monthIndex(due) ?? now) - now
            return ReserveEntry(line: l, contributed: contributed, spent: spent, due: due, monthsLeft: max(left, 0))
        }
        return out.sorted { ($0.due, $0.line.line) < ($1.due, $1.line.line) }
    }

    /// Lo que toca pagar en cada mes de un año (índice 0 = enero) según las partidas de cada varios meses.
    static func calendar(lines: [BudgetLine], year: Int) -> [Double] {
        (1...12).map { m in
            let month = String(format: "%04d-%02d", year, m)
            return lines.filter { $0.every > 1 && $0.amount > 0 && $0.isDue(month) }.reduce(0) { $0 + $1.amount }
        }
    }

    /// Lo que cuestan al año, repartido: cada cargo dividido entre los meses que separan un pago del siguiente.
    static func monthlyTotal(_ lines: [BudgetLine]) -> Double {
        lines.filter { $0.every > 1 }.reduce(0) { $0 + $1.monthlyReserve }
    }

    /// Avisos de cargos que se acercan sin lo apartado: solo de los que ya se empezaron a apartar (quien no usa las
    /// reservas no recibe un aviso por cada cargo) y de los que tocan dentro de 3 meses o menos.
    static func insights(_ entries: [ReserveEntry]) -> [BudgetInsight] {
        entries.compactMap { e in
            guard e.hasStarted, !e.isCovered, e.monthsLeft <= 3 else { return nil }
            let when = e.monthsLeft == 0 ? "toca este mes" : "toca en \(Budget.title(e.due).lowercased())"
            let text = e.monthsLeft == 0
                ? "\(e.line.name) \(when) y te faltan \(Money.format(e.missing)) de \(Money.format(e.line.amount)) por tener apartados."
                : "\(e.line.name) \(when): llevas \(Money.format(e.balance)) de \(Money.format(e.line.amount)). Aparta \(Money.format(e.perMonth)) al mes para llegar."
            return BudgetInsight(id: "reserva-\(e.line.name)", level: e.monthsLeft == 0 ? .bad : .warn, text: text, category: e.line.name)
        }
    }
}
