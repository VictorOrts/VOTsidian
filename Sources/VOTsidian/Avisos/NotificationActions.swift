import Foundation
import UserNotifications

/// A qué se refiere una notificación, para que sus botones sepan qué cambiar. Viaja en `userInfo`, así que sobrevive a cerrar la app.
enum ReminderTarget: Equatable, Sendable {
    /// La línea puede moverse o cambiar de prioridad desde que se programó: se busca por nota, texto y fecha.
    case task(file: String, text: String, due: Date)
    /// `slot`: qué toma del día es (0, la primera).
    case medication(name: String, slot: Int, injection: Bool)

    var userInfo: [String: String] {
        switch self {
        case .task(let file, let text, let due): ["tipo": "tarea", "nota": file, "texto": text, "fecha": DayKey.string(due)]
        case .medication(let name, let slot, let injection): ["tipo": injection ? "pinchazo" : "toma", "nombre": name, "toma": String(slot)]
        }
    }

    init?(_ info: [AnyHashable: Any]) {
        func s(_ k: String) -> String? { info[k] as? String }
        if s("tipo") == "tarea", let file = s("nota"), let text = s("texto"), let due = s("fecha").flatMap(DayKey.date) {
            self = .task(file: file, text: text, due: due)
        } else if let kind = s("tipo"), kind == "toma" || kind == "pinchazo", let name = s("nombre"), let slot = s("toma").flatMap({ Int($0) }) {
            self = .medication(name: name, slot: slot, injection: kind == "pinchazo")
        } else { return nil }
    }

    /// Una cita médica no lleva «Mañana»: cambiarla de día es cosa de la consulta, no de un botón.
    var category: ReminderCategory {
        switch self {
        case .task(let file, _, _): file == VaultPath.medico ? .appointment : .task
        case .medication(_, _, let injection): injection ? .injection : .medication
        }
    }
}

enum ReminderAction: String, CaseIterable, Sendable {
    case done = "hecha", snooze = "en-1-hora", tomorrow = "manana", taken = "tomada", injected = "pinchada"

    var title: String {
        switch self {
        case .done: "Hecha"
        case .snooze: "En 1 hora"
        case .tomorrow: "Mañana"
        case .taken: "Tomada"
        case .injected: "Me pinché"
        }
    }
}

enum ReminderCategory: String, CaseIterable, Sendable {
    case task = "tarea", appointment = "cita", medication = "toma", injection = "pinchazo"

    var actions: [ReminderAction] {
        switch self {
        case .task: [.done, .snooze, .tomorrow]
        case .appointment: [.done, .snooze]
        case .medication: [.taken]
        case .injection: [.injected]
        }
    }
}

extension Store {
    /// La tarea de una notificación, si sigue pendiente para ese día.
    func openTask(_ target: ReminderTarget) -> TaskItem? {
        guard case .task(let file, let text, let due) = target else { return nil }
        return tasks.first { !$0.done && !$0.muted && $0.file == file && $0.text == text && $0.due == due }
    }

    /// Hace lo que pide un botón de una notificación. `day` es el día en que salió: una toma marcada pasada la medianoche es de
    /// ese día. Devuelve qué falló, para decirlo en otra notificación (la ventana puede estar cerrada), o `nil` si fue bien.
    func perform(_ action: ReminderAction, on target: ReminderTarget, day: Date) -> String? {
        message = nil
        switch target {
        case .task(_, let text, _):
            guard let task = openTask(target) else { return "«\(text)» ya no está pendiente para ese día." }
            switch action {
            case .done: setTask(task, done: true)
            case .tomorrow: reschedule(task, to: DayKey.adding(days: 1, to: DayKey.today()))
            case .snooze, .taken, .injected: break
            }
        case .medication(let name, let slot, _):
            guard action == .taken || action == .injected else { return nil }
            guard let med = medicacion.meds.first(where: { $0.name == name }) else { return "«\(name)» ya no está en Medicación." }
            // Ya marcada en la app: otra vez sería una toma de más.
            guard medicacion.taken(med, on: day) <= slot else { return nil }
            if med.every > 1, medicacion.main?.name == med.name { injectToday(date: day) } else { take(med, date: day) }
        }
        return message
    }
}

/// Recibe los botones de las notificaciones y las enseña también con la app delante (macOS, si no se le dice, las calla).
@MainActor
final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate {
    private let store: Store

    init(store: Store) { self.store = store }

    /// Al arrancar y no después: si la app estaba cerrada, macOS la abre y entrega enseguida el botón pulsado.
    func install() {
        guard Notifier.available else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories(Set(ReminderCategory.allCases.map { c in
            UNNotificationCategory(identifier: c.rawValue, actions: c.actions.map { UNNotificationAction(identifier: $0.rawValue, title: $0.title) },
                                   intentIdentifiers: [])
        }))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let content = response.notification.request.content
        guard let action = ReminderAction(rawValue: response.actionIdentifier), let target = ReminderTarget(content.userInfo) else { return }
        await handle(action, target, title: content.title, day: DayKey.calendar().startOfDay(for: response.notification.date))
    }

    private func handle(_ action: ReminderAction, _ target: ReminderTarget, title: String, day: Date) async {
        let request: UNNotificationRequest
        if let problem = store.perform(action, on: target, day: day) {
            Log.notifications.notice("El botón \(action.rawValue, privacy: .public) de una notificación no se pudo aplicar")
            request = UNNotificationRequest(identifier: "error-\(UUID().uuidString)", content: Notifier.content("No se pudo cambiar", problem, nil), trigger: nil)
        } else if action == .snooze {
            let id = Notifier.snoozePrefix + ICS.stableID(target.userInfo.sorted { $0.key < $1.key }.map(\.value).joined(separator: "|"))
            request = UNNotificationRequest(identifier: id, content: Notifier.content(title, "Aplazado hace 1 hora.", target),
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false))
        } else { return }
        do { try await UNUserNotificationCenter.current().add(request) }
        catch { Log.notifications.error("macOS rechazó una notificación: \(error.localizedDescription, privacy: .public)") }
    }
}
