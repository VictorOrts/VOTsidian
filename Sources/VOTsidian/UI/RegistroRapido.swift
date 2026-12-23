import SwiftUI

// Lo que se apunta a diario, en un clic: en el panel Hoy, Inicio, «Cerrar el día» y la barra de menús.

/// «Marcar todos» los hábitos de un día (o quitarlos, si ya lo están).
struct AllHabitsButton: View {
    @Environment(Store.self) private var store
    let day: Date

    var body: some View {
        if let r = store.reviews[DayKey.weekKey(day)], !r.habits.isEmpty {
            let i = WeekReview.index(of: day)
            let all = r.habits.allSatisfy { $0.days[i] }
            Button { store.setAllHabits(on: day, done: !all) } label: {
                Label(all ? "Quitar todos" : day == DayKey.today() ? "Todos hechos hoy" : "Todos hechos", systemImage: all ? "arrow.uturn.backward" : "checkmark.circle")
            }
            .controlSize(.small)
            .help(all ? "Quita la marca de todos los hábitos de ese día" : "Marca todos los hábitos de ese día; luego quita el que no")
        }
    }
}

/// Los hábitos de un día como botones, con «Todos hechos». No sale si esa semana no tiene nota.
struct HabitChips: View {
    @Environment(Store.self) private var store
    let day: Date

    var body: some View {
        let _ = BodyCounter.hit("HabitChips")
        let key = DayKey.weekKey(day), i = WeekReview.index(of: day)
        if let r = store.reviews[key], !r.habits.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("Hábitos").font(.headline)
                    Text("\(r.habits.filter { $0.days[i] }.count)/\(r.habits.count)").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    Spacer()
                    AllHabitsButton(day: day)
                }
                FlowLayout(spacing: 6) {
                    ForEach(r.habits, id: \.name) { h in
                        let on = h.days[i]
                        Button { store.toggleHabit(key: key, habit: h.name, day: i) } label: {
                            Label(h.name, systemImage: on ? "checkmark" : "circle").font(.caption).lineLimit(1)
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(on ? Brand.accent : Color.primary.opacity(0.08), in: Capsule())
                                .foregroundStyle(on ? Color.white : Color.primary)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain).help(h.criterion)
                        .accessibilityValue(on ? "hecho" : "pendiente")
                    }
                }
                if day == DayKey.today() { HabitGaps() }
            }
        }
    }
}

/// Días de la última semana sin ningún hábito marcado, cada uno a un clic. Con uno marcado, el resto se dejó a propósito.
struct HabitGaps: View {
    @Environment(Store.self) private var store
    @AppStorage("habitGapsIgnored") private var ignoredRaw = ""

    var body: some View {
        let today = DayKey.today(), ignored = Set(ignoredRaw.split(separator: " ").map(String.init))
        let days = WeekReview.gaps(store.reviews, today: today).filter { !ignored.contains(DayKey.string($0)) }
        if !days.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Label(days.count == 1 ? "Un día sin marcar" : "\(days.count) días sin marcar", systemImage: "clock.arrow.circlepath").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    // Los descartados de hace más de una semana ya no salen: no hace falta recordarlos.
                    Button { ignoredRaw = (days.map(DayKey.string) + ignored.filter { $0 >= DayKey.string(DayKey.adding(days: -7, to: today)) }).sorted().joined(separator: " ") }
                        label: { Image(systemName: "xmark").font(.caption2).accessibilityLabel("Dejarlos en blanco") }
                        .buttonStyle(.borderless).foregroundStyle(.secondary).help("Dejarlos en blanco y no volver a preguntar")
                }
                FlowLayout(spacing: 6) {
                    ForEach(days, id: \.self) { d in
                        Button(DayKey.days(from: d, to: today) == 1 ? "Todos hechos ayer" : "Todos el \(DayKey.esLong(d, .dateTime.weekday(.wide).day()))") { store.setAllHabits(on: d, done: true) }
                            .controlSize(.small).help("Marca todos los hábitos del \(longDate(d))")
                    }
                }
            }
        }
    }
}

/// El peso de hoy sin salir de Inicio: el número e intro.
struct QuickWeightField: View {
    @Environment(Store.self) private var store
    @State private var text = ""

    /// Lo mismo que acepta «peso 101,2» en ⌘K.
    nonisolated static func kg(_ text: String) -> Double? {
        MD.number(text.replacingOccurrences(of: "kg", with: "").trimmingCharacters(in: .whitespaces)).flatMap { (30...400).contains($0) ? $0 : nil }
    }

    var body: some View {
        HStack {
            TextField(store.weight.last.map { "Peso de hoy (último: \(fmt($0.kg)))" } ?? "Peso de hoy, en kg", text: $text).onSubmit(save)
            Button("Apuntar", action: save).disabled(Self.kg(text) == nil)
        }
        .controlSize(.small)
    }

    private func save() {
        guard let kg = Self.kg(text) else { return }
        store.addWeight(date: DayKey.today(), kg: kg, note: "")
        text = ""
    }
}
