import Foundation
import Testing
@testable import VOTsidian

// Los botones de las notificaciones: qué llevan, qué cambian en las notas y qué pasa si la nota cambió entretanto.

private func inDays(_ n: Int) -> Date { DayKey.adding(days: n, to: DayKey.today()) }

private let medNote = """
# Medicación

## Medicamentos

| Medicamento | Dosis | Forma | Cada | Horas | Desde | Hasta | Nota |
|---|---|---|---|---|---|---|---|
| Metformina | 850 mg | Pastilla | 1 | 09:00, 21:00 | 2026-01-01 | | |
| Ozempic | 1 mg | Inyección | 7 | 10:00 | 2026-01-01 | | |

## Registro

| Fecha | Medicamento | Dosis | Zona | Notas |
|---|---|---|---|---|
"""

@MainActor private func medStore() throws -> Store {
    let store = Store(root: try syntheticVault())
    try medNote.write(to: store.url(VaultPath.medicacion), atomically: true, encoding: .utf8)
    store.reload()
    return store
}

@Test func reminderTargetsSurviveUserInfo() {
    let day = DayKey.date("2026-12-22")!
    for t in [ReminderTarget.task(file: "Inbox.md", text: "Llamar a «Ana» | 2", due: day),
              .medication(name: "Metformina", slot: 1, injection: false), .medication(name: "Ozempic", slot: 0, injection: true)] {
        #expect(ReminderTarget(t.userInfo) == t)
    }
    #expect(ReminderTarget([:]) == nil && ReminderTarget(["tipo": "tarea", "nota": "Inbox.md"]) == nil)
    #expect(ReminderTarget(["tipo": "toma", "nombre": "X", "toma": "nan"]) == nil)
}

@Test func eachKindOfReminderHasItsButtons() {
    let day = DayKey.date("2026-12-22")!
    #expect(ReminderTarget.task(file: "Inbox.md", text: "X", due: day).category.actions == [.done, .snooze, .tomorrow])
    #expect(ReminderTarget.task(file: VaultPath.medico, text: "X", due: day).category.actions == [.done, .snooze])
    #expect(ReminderTarget.medication(name: "X", slot: 0, injection: false).category.actions == [.taken])
    #expect(ReminderTarget.medication(name: "X", slot: 0, injection: true).category.actions == [.injected])
}

@MainActor @Test func taskButtonsChangeTheNote() throws {
    let store = Store(root: try syntheticVault())
    let today = DayKey.today()
    store.addTask("Regar las plantas", due: today, time: 17 * 60 + 30)
    let planned = Notifier.plan(ICS.events(store.reminderSources(), plan: ReminderPlan()), now: today, today: today)
    let target = try #require(planned.first { $0.title == "Regar las plantas" }?.target)
    // «En 1 hora» no toca la nota
    let before = store.read(VaultPath.inbox)
    #expect(store.perform(.snooze, on: target, day: today) == nil)
    #expect(store.read(VaultPath.inbox) == before && store.openTask(target) != nil)
    // la línea se mueve entre que sale el aviso y se pulsa el botón
    try before.replacingOccurrences(of: "# Inbox", with: "# Inbox\n\nUna línea más").write(to: store.url(VaultPath.inbox), atomically: true, encoding: .utf8)
    store.reload()
    #expect(store.perform(.tomorrow, on: target, day: today) == nil)
    let moved = try #require(store.tasks.first { $0.text == "Regar las plantas" })
    #expect(moved.due == inDays(1) && moved.time == 17 * 60 + 30)
    // el aviso viejo ya no vale: lo dice y no cambia nada
    let after = store.read(VaultPath.inbox)
    #expect(store.perform(.done, on: target, day: today) != nil && store.read(VaultPath.inbox) == after)
    #expect(store.openTask(target) == nil)
    #expect(store.perform(.done, on: .task(file: moved.file, text: moved.text, due: inDays(1)), day: today) == nil)
    #expect(store.tasks.first { $0.text == "Regar las plantas" }?.done == true)
}

@MainActor @Test func medicationButtonsNeverCountADoseTwice() throws {
    let store = try medStore()
    let today = DayKey.today()
    let met = try #require(store.medicacion.meds.first { $0.name == "Metformina" })
    let first = ReminderTarget.medication(name: "Metformina", slot: 0, injection: false)
    let second = ReminderTarget.medication(name: "Metformina", slot: 1, injection: false)
    #expect(store.perform(.taken, on: first, day: today) == nil && store.medicacion.taken(met, on: today) == 1)
    #expect(store.perform(.taken, on: first, day: today) == nil && store.medicacion.taken(met, on: today) == 1)   // dos veces el mismo aviso
    #expect(store.perform(.taken, on: second, day: today) == nil && store.medicacion.taken(met, on: today) == 2)
    // pulsado pasada la medianoche: es del día del aviso
    #expect(store.perform(.taken, on: first, day: inDays(-1)) == nil && store.medicacion.taken(met, on: inDays(-1)) == 1)
    let shot = ReminderTarget.medication(name: "Ozempic", slot: 0, injection: true)
    #expect(store.perform(.injected, on: shot, day: today) == nil)
    #expect(store.medicacion.last?.date == today && store.medicacion.last?.site.isEmpty == false)
    #expect(store.perform(.taken, on: .medication(name: "Otro", slot: 0, injection: false), day: today) != nil)
}

@MainActor @Test func dosesAlreadyTakenDoNotNotifyToday() throws {
    let store = try medStore()
    let today = DayKey.today()
    func hours() -> [Int] {
        Notifier.plan(ICS.events(store.reminderSources(), plan: ReminderPlan()), now: today, today: today)
            .filter { $0.title.contains("Metformina") && DayKey.string($0.fire) == DayKey.string(today) }
            .map { DayKey.calendar().component(.hour, from: $0.fire) }
    }
    #expect(hours() == [9, 21])
    store.take(try #require(store.medicacion.meds.first { $0.name == "Metformina" }))
    #expect(hours() == [21])
    // en Calendar el evento que se repite sigue igual
    #expect(ICS.events(store.reminderSources(), plan: ReminderPlan()).filter { $0.title.contains("Metformina") }.count == 2)
}
