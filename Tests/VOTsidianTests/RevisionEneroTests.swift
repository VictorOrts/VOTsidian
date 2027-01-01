import Foundation
import Testing
@testable import VOTsidian

// MARK: - Revisión de enero de 2027

private func d(_ s: String) -> Date { DayKey.date(s)! }

@Test func quarterToAndMidnightAreTheRightHour() {
    func t(_ s: String) -> String? { NaturalDate.extractTime(s).minutes.map(TimeOfDay.text) }
    // «menos cuarto» se resta después de decidir si es de la tarde, no antes
    #expect(t("a la 1 menos cuarto") == "12:45")
    #expect(t("a las 7 menos cuarto") == "06:45")
    #expect(t("a las 5 menos cuarto") == "16:45")
    #expect(t("a las 7 menos cuarto de la tarde") == "18:45")
    #expect(t("a la 1 menos cuarto de la madrugada") == "00:45")
    // las 12 de la noche no son mediodía: el final de ese día
    #expect(t("a las 12 de la noche") == "23:59")
    #expect(t("a las 12 menos cuarto de la noche") == "23:45")
    #expect(t("a las 12 y media de la noche") == "00:30")
    #expect(t("a las 12 de la madrugada") == "00:00")
    #expect(t("a las 2 de la noche") == "02:00" && t("a las 8 de la noche") == "20:00")
    #expect(t("a las 12 de la mañana") == "12:00" && t("a las 12") == "12:00" && t("a las 12 de la tarde") == "12:00")
}

@Test func whatIsRecordedIsNeverInTheFuture() {
    let today = d("2026-10-21")   // miércoles
    func p(_ s: String, _ day: Date? = nil) -> QuickCommand? { QuickCommand.parse(s, today: day ?? today) }
    #expect(p("peso 80 el lunes") == .weight(80, d("2026-10-19")))
    #expect(p("pinchazo el domingo") == .injection(d("2026-10-18")))
    #expect(p("dormí 7 el 15") == .sleep(7, d("2026-10-15")))
    #expect(p("cintura 90 el 3/5") == .measure("Cintura", 90, d("2026-05-03")))
    #expect(p("peso 80 el 31", d("2027-03-05")) == .weight(80, d("2027-01-31")))   // febrero no tiene 31
    #expect(p("peso 80 el 29/2", d("2027-03-05")) == .weight(80, d("2024-02-29")))
    // mañana aún no ha pasado: no es un registro
    #expect(p("pinchazo mañana") == nil && p("peso 80 mañana") == nil && p("peso 80 el 3/5/2030") == nil)
    // una tarea sí mira hacia delante
    #expect(p("tarea llamar el lunes") == .task(.init(text: "llamar", date: d("2026-10-26"))))
}

@Test func everyFewHoursIsDaily() {
    #expect(Medication.every("cada 8 horas") == 1 && Medication.every("12 h") == 1 && Medication.every("cada 24 horas") == 1)
    #expect(Medication.every("cada 48 horas") == 2 && Medication.every("cada 72h") == 3)
    #expect(Medication.every("cada 8 horas si hace falta") == 0 && Medication.every("cada 8 días") == 8)
}

@Test func aTreatmentThatEndsHasNoDoseAfterwards() throws {
    var med = Medication(name: "Semanal")
    med.every = 7
    med.end = d("2026-10-25")
    let data = MedicacionData(meds: [med], intakes: [Dose(date: d("2026-10-20"), dose: "1", site: "", note: "", line: 9, med: "Semanal")])
    #expect(data.next(of: med) == nil)
    #expect(ICS.events(ReminderSources(medicacion: data), plan: ReminderPlan(), today: d("2026-10-21")).filter { $0.uid.hasPrefix("med-") }.isEmpty)
    med.end = d("2026-10-27")
    let last = MedicacionData(meds: [med], intakes: data.intakes)
    #expect(last.next(of: med) == d("2026-10-27"))
    // la toma del último día entra: «UNTIL» llega al final de ese día
    let event = try #require(ICS.events(ReminderSources(medicacion: last), plan: ReminderPlan(), today: d("2026-10-21")).first { $0.uid.hasPrefix("med-") })
    #expect(event.rule?.hasSuffix("UNTIL=20261027T235959") == true)
    let until = CalendarEventSpec.Recurrence.parse(event.rule ?? "")?.until
    #expect(until.map { $0 > TimeOfDay.date(event.minutes ?? 0, on: d("2026-10-27")) } == true)
    #expect(Notifier.plan([event], now: d("2026-10-21"), today: d("2026-10-21")).count == 1)
}

@MainActor @Test func twoMeasuresOfTheSameDayShareTheRow() throws {
    let store = Store(root: try syntheticVault())
    let today = DayKey.today()
    store.writeNote(Measures.file, text: Measures.template)
    store.run(.measure("Cintura", 90, today))
    store.run(.measure("Cadera", 100, today))
    store.run(.measure("Cintura", 89.5, today))
    let records = Measures.parse(store.read(Measures.file)).records
    #expect(records.count == 1)
    #expect(records.first?.values == ["Cintura": 89.5, "Cadera": 100])
    store.run(.measure("Cintura", 91, DayKey.adding(days: -30, to: today)))
    #expect(Measures.parse(store.read(Measures.file)).records.map { $0.values["Cintura"] } == [91, 89.5])
}

@Test func siriSkipsTheDiaryAndSpeaksWithoutMarks() {
    func item(_ title: String, _ kind: AgendaItem.Kind) -> AgendaItem { AgendaItem(id: title, kind: kind, title: title, date: DayKey.today()) }
    #expect(SiriText.day([item("Nota del día", .diary), item("Peso 80 kg", .weight), item("Toma Semanal 1", .dose)], overdue: 0) == "Hoy no tienes nada en la agenda.")
    #expect(SiriText.day([item("Apuntarlo en [[Peso]] **ya**", .task)], overdue: 0) == "Hoy tienes una cosa: Apuntarlo en Peso ya.")
}

@MainActor @Test func buyingAgainUnchecksWhatWasBought() throws {
    let store = Store(root: try syntheticVault())
    store.writeNote(Shopping.file, text: "# Compra\n\n## Lácteos y huevos\n- [x] Leche\n- [ ] Huevos\n")
    #expect(store.addShoppingSorted(["leche", "huevos"]).reduce(0) { $0 + $1.count } == 1)
    #expect(store.shoppingItems.map(\.done) == [false, false])
}

@Test func milestonesFollowTheDirectionOfTheGoal() {
    func weight(from initial: Double, to goal: Double, _ kilos: [Double]) -> WeightData {
        WeightData(initialKg: initial, goalKg: goal, records: kilos.enumerated().map { WeightRecord(date: DayKey.adding(days: $0 * 30, to: d("2026-08-01")), kg: $1, note: "", line: $0) })
    }
    let up = weight(from: 60, to: 70, [60, 62, 63])
    #expect(up.reached(65) == nil && up.reached(62)?.kg == 62)   // antes salía conseguido desde el primer día
    #expect(up.isBeforeGoal(65) && !up.isBeforeGoal(72))
    #expect(up.daysTo(65, rate: 1) == 60 && up.daysTo(65, rate: -1) == nil)
    let down = weight(from: 90, to: 80, [90, 88, 86])
    #expect(down.reached(85) == nil && down.reached(88)?.kg == 88)
    #expect(down.isBeforeGoal(85) && !down.isBeforeGoal(78))
    #expect(down.daysTo(85, rate: -1) == 30 && down.daysTo(85, rate: 1) == nil && down.daysTo(85, rate: nil) == nil && down.daysTo(85, rate: 0) == nil)
}

@Test func anExpenseOnThe31stStaysOnThe31st() {
    #expect(RentaDraft.parse("gafas 120 € el 31", today: d("2027-03-05"))?.date == d("2027-01-31"))
    #expect(RentaDraft.parse("gafas 120 € el lunes", today: d("2026-10-21"))?.date == d("2026-10-19"))
}

@MainActor @Test func theMenuDoesNotAskAgainForWhatWasJustBought() throws {
    let store = Store(root: try syntheticVault())
    store.writeNote(Shopping.file, text: "# Compra\n\n## Otros\n- [x] Arroz\n")
    store.writeNote(WeeklyMenu.file, text: "# Menú\n\n## Lista de la compra\n- **Otros:** arroz, lentejas\n")
    store.generateShoppingFromMenu()
    #expect(store.shoppingItems.first { $0.text == "Arroz" }?.done == true)
    #expect(store.shoppingItems.contains { $0.text == "Lentejas" && !$0.done })
}
