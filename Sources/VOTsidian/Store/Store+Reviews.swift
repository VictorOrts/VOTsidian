import AppKit
import Foundation
import SwiftUI

// Hábitos: una nota por semana (`Revisión semanal AAAA-Wss.md`).
extension Store {
    func reviewFile(_ key: String) -> String { "\(VaultPath.revisiones)/Revisión semanal \(key).md" }

    /// La nota de esta semana, con los hábitos de la anterior, para poder marcarlos sin crear nada a mano. La piden las vistas
    /// que enseñan los hábitos de hoy. Si está en iCloud sin descargar no se crea otra.
    func ensureThisWeek() {
        let key = DayKey.weekKey(DayKey.today())
        guard isValid, reviews[key] == nil, !pendingDownloads.contains(reviewFile(key)) else { return }
        createReview(key: key, monday: DayKey.weekStart(DayKey.today()))
    }

    func createReview(key: String, monday: Date) {
        let rel = reviewFile(key)
        guard !FileManager.default.fileExists(atPath: url(rel).path) else { return }
        ensureBackup()
        do {
            try FileManager.default.createDirectory(at: url(VaultPath.revisiones), withIntermediateDirectories: true)
            try Template.week(key: key, monday: monday, habits: habitDefs).write(to: url(rel), atomically: true, encoding: .utf8)
        } catch { message = "No se pudo crear la nota de la semana: \(error.localizedDescription)"; return }
        reload()
        connectWeek(key: key, monday: monday)
    }

    /// Enlaza la nota nueva con la de la semana anterior (y viceversa).
    func connectWeek(key: String, monday: Date) {
        let name = "Revisión semanal \(key)"
        var related: [String] = []
        let prevKey = DayKey.weekKey(DayKey.adding(days: -7, to: monday))
        if reviews[prevKey] != nil {
            related.append("Revisión semanal \(prevKey)")
            edit(reviewFile(prevKey), quiet: true) { Edit.addRelated($0, links: [name]) }
        }
        if !related.isEmpty { edit(reviewFile(key), quiet: true) { Edit.addRelated($0, links: related) } }
    }

    /// Una nota del día nueva se enlaza con la revisión de su semana, o con el Inbox si aún no existe.
    func connectDiary(_ day: Date) {
        let key = DayKey.weekKey(day)
        let link = reviews[key] != nil ? "Revisión semanal \(key)" : "Inbox"
        edit(Store.diaryPath(day), quiet: true) { Edit.addRelated($0, links: [link]) }
    }

    /// Notas que no enlazan a ninguna ni reciben enlaces.
    func isolatedNotes() -> [NoteFile] {
        notes.filter { (outLinks[$0.path] ?? []).isEmpty && (backLinks[$0.path] ?? []).isEmpty }
    }

    func toggleHabit(key: String, habit: String, day: Int) {
        edit(reviewFile(key)) { Edit.toggleHabit($0, habit: habit, day: day) }
    }

    /// Todos los hábitos de un día de una vez (se deshace de una vez).
    func setAllHabits(on day: Date, done: Bool) {
        edit(reviewFile(DayKey.weekKey(day))) { Edit.setAllHabits($0, day: WeekReview.index(of: day), done: done) }
    }
}
