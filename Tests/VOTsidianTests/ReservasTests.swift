import Foundation
import Testing
@testable import VOTsidian

private func month(_ m: String, moves: [String] = []) -> Budget {
    let text = """
    ## Ingresos
    | Concepto | Previsto | Real |
    | :--- | ---: | ---: |
    | Nómina | 2000 | |

    ## Partidas
    | Partida | Previsto | Tipo | Pagado | Día | Cada | Desde |
    | :--- | ---: | :--- | :---: | ---: | :---: | :--- |
    | IBI | 600 | Fijo |  | 5 | 12 | 2026-09 |
    | Renta | 300 | Fijo |  | 30 | 12 | 2026-06 |
    | Vivienda | 850 | Fijo |  | 1 |  |  |
    | Reservas | 0 | Ahorro |  |  |  |  |

    ## Movimientos
    | Fecha | Importe | Partida | Nota |
    | :--- | ---: | :--- | :--- |
    \(moves.joined(separator: "\n"))
    """
    return Parse.budget(text, month: m, path: "Finanzas/Gastos/\(m).md")
}

@Test func reserveBalanceIsContributionsMinusPayments() throws {
    let jun = month("2026-06", moves: ["| 2026-06-10 | 100 | Reservas | reserva: IBI |", "| 2026-06-10 | 50 | Reservas | Reserva: Renta |"])
    let jul = month("2026-07", moves: ["| 2026-07-10 | 100 | Reservas | reserva: IBI |"])
    let es = ReserveFund.entries(current: jul, history: [jun, jul])
    let ibi = try #require(es.first { $0.line.name == "IBI" }), renta = try #require(es.first { $0.line.name == "Renta" })
    #expect(ibi.contributed == 200 && ibi.balance == 200 && ibi.missing == 400)
    #expect(ibi.due == "2026-09" && ibi.monthsLeft == 2 && ibi.perMonth == 200)
    #expect(renta.balance == 50 && renta.due == "2027-06" && renta.monthsLeft == 11)
    #expect(es.map(\.line.name) == ["IBI", "Renta"])            // por mes en que tocan
}

@Test func paymentsComeOutOfTheReserveAndTheNextCycleStarts() throws {
    let aug = month("2026-08", moves: ["| 2026-08-10 | 600 | Reservas | reserva: IBI |"])
    let sep = month("2026-09", moves: ["| 2026-09-05 | 600 | IBI | pago |"])
    let es = ReserveFund.entries(current: sep, history: [aug, sep])
    let ibi = try #require(es.first { $0.line.name == "IBI" })
    #expect(ibi.spent == 600 && ibi.balance == 0)
    #expect(ibi.due == "2027-09" && ibi.monthsLeft == 12)       // ya pagado este mes: lo siguiente
    // Un pago anterior a la primera aportación no resta.
    let early = month("2026-05", moves: ["| 2026-05-05 | 500 | IBI | antes |"])
    let e2 = ReserveFund.entries(current: aug, history: [early, aug]).first { $0.line.name == "IBI" }
    #expect(e2?.spent == 0 && e2?.balance == 600 && e2?.isCovered == true)
}

@Test func dueThisMonthNeedsEverythingNow() throws {
    let sep = month("2026-09", moves: ["| 2026-09-01 | 100 | Reservas | reserva: IBI |"])
    let ibi = try #require(ReserveFund.entries(current: sep, history: [sep]).first { $0.line.name == "IBI" })
    #expect(ibi.monthsLeft == 0 && ibi.missing == 500 && ibi.perMonth == 500)
    let alerts = ReserveFund.insights([ibi])
    #expect(alerts.count == 1 && alerts[0].level == .bad)
}

@Test func reserveAlertsOnlyForStartedAndNearCharges() throws {
    let sep = month("2026-09")
    #expect(ReserveFund.insights(ReserveFund.entries(current: sep, history: [sep])).isEmpty)   // nada apartado: sin avisos
    let dec = month("2025-12", moves: ["| 2025-12-01 | 50 | Reservas | reserva: Renta |"])
    #expect(ReserveFund.insights(ReserveFund.entries(current: dec, history: [dec])).isEmpty)   // la renta está a 6 meses; el IBI sin empezar
    let mar = month("2026-03", moves: ["| 2026-03-01 | 50 | Reservas | reserva: Renta |"])
    #expect(ReserveFund.insights(ReserveFund.entries(current: mar, history: [mar])).count == 1)  // a 3 meses y sin cubrir
}

@Test func yearCalendarAndMonthlyTotal() throws {
    let b = month("2026-10")
    let cal = ReserveFund.calendar(lines: b.lines, year: 2026)
    #expect(cal.count == 12 && cal[8] == 600 && cal[5] == 300 && cal.reduce(0, +) == 900)
    #expect(ReserveFund.monthlyTotal(b.lines) == 75)
}

@Test func nonsenseNotesAreNotContributions() {
    #expect(ReserveFund.target(ofNote: "reserva:") == nil && ReserveFund.target(ofNote: "pan") == nil)
    #expect(ReserveFund.target(ofNote: "  Reserva:  Ibi ") == "ibi")
}

@MainActor @Test func settingAsideAppendsASavingMoveAndUndoes() throws {
    let store = try undoVault()
    let date = try #require(DayKey.date("2026-09-14"))
    store.addExpense(10, category: "Alimentación", note: "pan", date: date)
    var b = try #require(store.budget("2026-09"))
    store.addBudgetLine(b, name: "IBI", amount: 600, kind: .fijo, every: 12, start: "2026-12")
    b = try #require(store.budget("2026-09"))
    let ibi = try #require(b.line(named: "IBI"))
    let hadSaving = b.lines.contains { $0.kind == .ahorro }
    store.setAside(150, for: ibi, in: b, date: date)
    let after = try #require(store.budget("2026-09"))
    let move = try #require(after.moves.first { ReserveFund.target(ofNote: $0.note) == "ibi" })
    #expect(move.amount == 150 && after.lines.first { MD.fold($0.name) == move.key }?.kind == .ahorro)
    #expect(hadSaving || after.line(named: "Reservas") != nil)
    let e = try #require(store.reserveEntries(after).first)
    #expect(e.balance == 150 && e.monthsLeft == 3 && e.perMonth == 150)
    store.undo()
    #expect(store.budget("2026-09")?.moves.contains { ReserveFund.target(ofNote: $0.note) != nil } == false)
}
