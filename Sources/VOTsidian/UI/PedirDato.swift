import SwiftUI

// «Pesarse» y «Medir cintura» se marcaban como hechas y el número no llegaba a ninguna parte. Al completar una tarea que enlaza la
// nota Peso o Medidas sin dato reciente se pide el número; y al apuntarlo primero, la tarea se marca sola.

enum BodyDatum: Equatable, Identifiable {
    case weight
    case measure(String)
    var id: String { field ?? "Peso" }
    var field: String? { if case .measure(let f) = self { f } else { nil } }

    /// Lo que pide una tarea: tiene que empezar por el verbo y enlazar la nota («Revisar [[Peso]]» no es pesarse).
    static func asked(by text: String, weightNote: String, measuresNote: String) -> BodyDatum? {
        guard MD.hasDoubleBracket(text) else { return nil }
        let links = Set(Links.extract(text).map { MD.fold($0) }), t = MD.fold(text)
        if links.contains(MD.fold(weightNote)), ["pesar", "registrar el peso", "apuntar el peso"].contains(where: t.hasPrefix) { return .weight }
        if links.contains(MD.fold(measuresNote)), t.hasPrefix("medir") { return .measure(Measures.fields.first { MD.contains(t, MD.fold($0)) } ?? "Cintura") }
        return nil
    }
}

extension Store {
    func datum(askedBy t: TaskItem) -> BodyDatum? {
        guard isVisible(.peso) else { return nil }
        func name(_ rel: String) -> String { ((rel as NSString).lastPathComponent as NSString).deletingPathExtension }
        return BodyDatum.asked(by: t.text, weightNote: name(VaultPath.peso), measuresNote: name(VaultPath.medidas))
    }

    /// Hay un dato de los últimos tres días: la tarea ya estaba cumplida.
    private func isRecent(_ d: BodyDatum, today: Date) -> Bool {
        let last: Date? = switch d {
        case .weight: weight.last?.date
        case .measure(let f): Measures.parse(read(VaultPath.medidas)).records.last { $0.values[f] != nil }?.date
        }
        return last.map { DayKey.days(from: $0, to: today) <= 3 } ?? false
    }

    /// Lo que falta por apuntar al completar `t`, si pide un dato y no lo hay.
    func missingDatum(for t: TaskItem, today: Date = DayKey.today()) -> BodyDatum? {
        guard let d = datum(askedBy: t), !isRecent(d, today: today) else { return nil }
        if case .measure = d, !exists(VaultPath.medidas) { return nil }
        return d
    }

    /// Marca las tareas de hoy o atrasadas que pedían el dato que se acaba de apuntar. Uno de otro día no cuenta.
    func completeTasks(asking wanted: (BodyDatum) -> Bool, on day: Date) {
        guard day == DayKey.today() else { return }
        changeTasks(tasks.filter { t in !t.done && (t.due.map { $0 <= day } ?? false) && datum(askedBy: t).map(wanted) == true }) { Edit.complete($0, task: $1) }
    }
}

struct DatumSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let datum: BodyDatum
    @State private var text = ""
    @FocusState private var focused: Bool

    private var value: Double? { datum == .weight ? QuickWeightField.kg(text) : MD.number(text).flatMap { $0 > 0 && $0 < 400 ? $0 : nil } }
    private var unit: String { datum.field.map { Measures.units[$0] ?? "cm" } ?? "kg" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(datum.field.map { "\($0): ¿cuánto ha salido?" } ?? "¿Cuánto has pesado?").font(.title3.weight(.semibold))
            HStack {
                TextField(datum == .weight ? store.weight.last.map { "Último: \(fmt($0.kg))" } ?? "105,5" : "95", text: $text).focused($focused).onSubmit(save)
                Text(unit).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Ahora no") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apuntar", action: save).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).disabled(value == nil)
            }
        }
        .padding(22).frame(width: 340)
        .onAppear { focused = true }
    }

    private func save() {
        guard let value else { return }
        store.run(datum.field.map { .measure($0, value, DayKey.today()) } ?? .weight(value, DayKey.today()))
        dismiss()
    }
}
