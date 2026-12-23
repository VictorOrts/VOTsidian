import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct RentaView: View {
    @Environment(Store.self) private var store
    @State private var picked: Int?
    @State private var spec: RowSpec?
    @State private var showSummary = false
    @State private var newPaper = ""
    /// Frase que una sugerencia pasa al campo para revisarla antes de guardar.
    @State private var review: RentaReview?
    @State private var closed: Set<String> = []

    var body: some View {
        let _ = BodyCounter.hit("RentaView")
        let year = picked ?? store.rentaDefaultYear()
        let data = store.rentas[year] ?? RentaData(year: year)
        let today = DayKey.today()
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header(year, data)
                tiles(data, today: today)
                RentaAddCard(year: year, review: $review)
                RentaDiaryCard(year: year, review: $review)
                RentaMissingCard(year: year, review: $review)
                groups(data, year: year, today: today)
                papers(data, year: year)
                Text("Las explicaciones son orientativas: compruébalo en Renta WEB o con tu gestoría antes de presentar.").font(.caption).foregroundStyle(.secondary)
            }
            .padding(24)
            .readableWidth()
        }
        .navigationTitle("Renta")
        .sheet(item: $spec) { RowSheet(spec: $0) }
        .sheet(isPresented: $showSummary) { SummarySheet(text: Renta.summary(data), title: "Resumen de la renta \(String(year))") }
    }

    private func header(_ year: Int, _ data: RentaData) -> some View {
        let years = store.rentaYears
        return HStack(spacing: 10) {
            Button { picked = years.last { $0 < year } } label: { Image(systemName: "chevron.left").accessibilityLabel("Año anterior") }
                .disabled(!years.contains { $0 < year })
            VStack(alignment: .leading, spacing: 1) {
                Text("Renta \(String(year))").font(.title2.weight(.semibold))
                Text(data.filed.map { "Presentada el \(DayKey.dmy($0))" } ?? "Se presenta en \(Renta.season(year))").font(.caption).foregroundStyle(data.filed == nil ? .secondary : Brand.accent)
            }
            Button { picked = years.first { $0 > year } } label: { Image(systemName: "chevron.right").accessibilityLabel("Año siguiente") }
                .disabled(!years.contains { $0 > year })
            Spacer()
            if store.rentas[year] != nil {
                Button { showSummary = true } label: { Label("Resumen", systemImage: "doc.on.clipboard") }.help("Todo por categorías, para copiarlo al hacer la renta o mandarlo a la gestoría")
                Menu {
                    Button("Abrir la nota") { store.pendingNote = Renta.file(year) }
                    Button("Ver los justificantes en Finder") { showReceipts(year) }
                    // Solo desde que empieza la campaña: antes no se puede haber presentado.
                    if data.filed != nil { Button("Marcar como sin presentar") { store.setProperty(Renta.file(year), key: "presentada", value: "") } }
                    else if DayKey.make(year + 1, 4, 1).map({ DayKey.today() >= $0 }) == true {
                        Button("Ya la he presentado") { store.setProperty(Renta.file(year), key: "presentada", value: DayKey.string(DayKey.today())) }
                    }
                } label: { Image(systemName: "ellipsis.circle").accessibilityLabel("Más opciones") }
                    .menuStyle(.borderlessButton).fixedSize()
            }
        }
    }

    private func tiles(_ d: RentaData, today: Date) -> some View {
        let upcoming = d.upcoming(today: today).reduce(0) { $0 + $1.amount }
        let missing = d.missingReceipts(today: today).count, done = d.papers.filter(\.done).count
        return TileRow {
            Tile(title: "Apuntado", value: d.entries.isEmpty ? "–" : Renta.text(d.total), note: "\(d.entries.count) \(d.entries.count == 1 ? "apunte" : "apuntes")")
            Tile(title: "Por pagar", value: upcoming == 0 ? "–" : Renta.text(upcoming), note: "cuotas de más adelante")
            Tile(title: "Sin justificante", value: "\(missing)", note: d.entries.isEmpty ? "facturas y recibos" : missing == 0 ? "todo guardado" : "arrastra la factura a su línea", tint: Brand.warn)
            Tile(title: "Papeles", value: d.papers.isEmpty ? "–" : "\(done)/\(d.papers.count)", note: "certificados y recibos", tint: done == d.papers.count ? Brand.accent : nil)
        }
    }

    // MARK: Apuntes por categoría

    @ViewBuilder private func groups(_ d: RentaData, year: Int, today: Date) -> some View {
        if d.entries.isEmpty {
            Card(title: "Gastos", icon: "list.bullet.rectangle") { EmptyNote("Nada apuntado en \(String(year)). Escribe arriba el primero: «comunidad 60 € cada mes».") }
        }
        ForEach(d.groups, id: \.category) { g in
            let c = RentaCategory.named(g.category)
            Card(title: g.category, icon: c?.icon ?? "tag", info: c?.hint) {
                ForEach(shown(g)) { e in RentaRow(entry: e, year: year, today: today) { spec = RowSpec(file: Renta.file(year), mode: .edit(line: e.line), title: "gasto") } }
                HStack {
                    if g.entries.count > 6 {
                        Button(closed.contains(g.category) ? "Ver solo 6" : "Ver los \(g.entries.count)") { closed.formSymmetricDifference([g.category]) }.buttonStyle(.accentLink).font(.callout)
                    }
                    Spacer()
                    Text("Total").foregroundStyle(.secondary)
                    Text(Renta.text(g.total)).fontWeight(.semibold).monospacedDigit()
                }
            }
        }
    }

    private func shown(_ g: (category: String, total: Double, entries: [RentaEntry])) -> [RentaEntry] {
        closed.contains(g.category) ? g.entries : Array(g.entries.prefix(6))
    }

    // MARK: Papeles

    @ViewBuilder private func papers(_ d: RentaData, year: Int) -> some View {
        if store.rentas[year] != nil {
            Card(title: "Papeles", icon: "folder.badge.questionmark", info: "Lo que suele hacer falta al presentar. La mayoría llega entre enero y abril de \(String(year + 1)).") {
                ForEach(d.papers) { p in
                    Button { store.togglePaper(p, year: year) } label: {
                        HStack {
                            Image(systemName: p.done ? "checkmark.circle.fill" : "circle").foregroundStyle(p.done ? Brand.accent : .secondary)
                            Text(p.name).strikethrough(p.done).foregroundStyle(p.done ? .secondary : .primary)
                            Spacer()
                        }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityValue(p.done ? "lo tengo" : "falta")
                    .contextMenu { Button("Quitar de la lista") { store.deleteRow(file: Renta.file(year), line: p.line, expectFirst: p.name) } }
                }
                HStack {
                    TextField("Otro papel (contrato, factura…)", text: $newPaper).onSubmit { addPaper(year) }
                    Button("Añadir") { addPaper(year) }.disabled(newPaper.trimmingCharacters(in: .whitespaces).isEmpty)
                }.controlSize(.small)
            }
        }
    }

    private func addPaper(_ year: Int) {
        let t = newPaper.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        store.edit(Renta.file(year)) { Edit.addRow($0, section: "Papeles", cells: [Edit.cellText(t), ""]) }
        newPaper = ""
    }

    private func showReceipts(_ year: Int) {
        let dir = store.url(Renta.receipts(year))
        if FileManager.default.fileExists(atPath: dir.path) { NSWorkspace.shared.open(dir) } else { store.message = "Todavía no hay justificantes de \(year). Arrastra una factura a su línea." }
    }
}

// MARK: - Apuntar

private struct RentaReview: Equatable {
    var text: String
    /// Desde qué día se entiende la frase.
    var day: Date
    /// Título que tenía encima, para la categoría.
    var context = ""
    /// Lo que va en «Notas» al guardar.
    var note = ""
}

/// La frase y, debajo, lo que se ha entendido: categoría, fecha y cuotas se corrigen ahí mismo antes de guardar.
private struct RentaAddCard: View {
    @Environment(Store.self) private var store
    let year: Int
    @Binding var review: RentaReview?
    @State private var text = ""
    @State private var category: RentaCategory?
    @State private var date: Date?
    @State private var parts: Int?
    @State private var step: Int?
    @State private var feedback = ""
    @FocusState private var focused: Bool

    private var draft: RentaDraft? {
        guard var d = RentaDraft.parse(text, today: review?.day ?? DayKey.today(), context: context, history: store.rentaHistory) else { return nil }
        if let category { d.category = category }
        if let date { d.date = date }
        if let parts { d.parts = parts }
        if let step { d.step = step }
        return d
    }
    private var context: String { review?.context ?? "" }

    var body: some View {
        let d = draft
        Card(title: "Apuntar un gasto", icon: "plus.circle", info: "Escribe qué y cuánto. También entiende la fecha («el 5 de octubre»), las cuotas («en 4 cuotas», «cada trimestre») y lo que se repite («60 € cada mes»). En ⌘K: «renta ibi 312,40».") {
            HStack {
                TextField("derrama tejado 180,43 en 4 cuotas", text: $text).focused($focused).onSubmit(save)
                Button("Añadir", action: save).buttonStyle(.borderedProminent).disabled(d == nil)
            }
            if let d {
                FlowLayout(spacing: 12) {
                    Text("\(d.concept) · \(Renta.text(d.amount))").fontWeight(.medium).padding(.vertical, 3)
                    Picker("Categoría", selection: Binding(get: { d.category }, set: { category = $0 })) {
                        ForEach(RentaCategory.allCases) { Label($0.rawValue, systemImage: $0.icon).tag($0) }
                    }.labelsHidden().fixedSize()
                    DatePicker(d.parts > 1 ? "Primera" : "Fecha", selection: Binding(get: { d.date }, set: { date = DayKey.calendar().startOfDay(for: $0) }), displayedComponents: .date).fixedSize()
                    Stepper("\(d.parts) \(d.parts == 1 ? "pago" : "cuotas")", value: Binding(get: { d.parts }, set: { parts = $0 }), in: 1...RentaDraft.maxParts).fixedSize()
                    if d.parts > 1 {
                        Picker("Cada", selection: Binding(get: { d.step }, set: { step = $0 })) {
                            ForEach(RentaDraft.stepNames.keys.sorted(), id: \.self) { Text(RentaDraft.stepNames[$0]!).tag($0) }
                        }.labelsHidden().fixedSize()
                    }
                }
                .controlSize(.small)
                Label(explain(d), systemImage: "arrow.turn.down.right").font(.caption).foregroundStyle(.secondary)
            } else if !text.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("Falta el importe o el nombre: «ibi 312,40».").font(.caption).foregroundStyle(.secondary)
            } else if !feedback.isEmpty {
                Label(feedback, systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(Brand.accent)
            }
        }
        // Otra frase es otro gasto: lo corregido a mano valía para la anterior.
        .onChange(of: text.isEmpty) { if text.isEmpty { reset(); review = nil } }
        .onChange(of: review) { if let r = review { reset(); text = r.text; focused = true } }
    }

    private func explain(_ d: RentaDraft) -> String {
        let years = Set(d.payments.map { Renta.year($0.date) }).sorted()
        let place = "va a " + years.map { "Renta \($0)" }.joined(separator: " y ")
        return (d.planText.map { $0 + "; " } ?? "") + place
    }

    private func reset() { category = nil; date = nil; parts = nil; step = nil }

    private func save() {
        guard let d = draft else { return }
        store.addRenta(d, note: review?.note ?? "")
        feedback = "\(d.concept): \(d.planText ?? Renta.text(d.amount)), en \(d.category.rawValue)"
        text = ""; review = nil; reset()
        focused = true
    }
}

// MARK: - Lo que ya está en el diario

/// Importes escritos en las notas del día. Vista aparte: lee todas las del año, y solo ella se repinta al cambiar una.
private struct RentaDiaryCard: View {
    @Environment(Store.self) private var store
    let year: Int
    @Binding var review: RentaReview?
    @AppStorage("rentaIgnored") private var ignoredRaw = ""

    var body: some View {
        let ignored = Set(ignoredRaw.split(separator: "\n").map(String.init))
        let list = store.rentaSuggestions(year, ignored: ignored)
        if !list.isEmpty {
            Card(title: "Lo escribiste en tu diario", icon: "text.page.badge.magnifyingglass", info: "Líneas con dinero de tus notas del día que aún no están aquí. Al añadirlas se quedan también en el diario.") {
                ForEach(list.prefix(8)) { s in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(s.draft.concept) · \(s.draft.planText ?? Renta.text(s.draft.amount))").fontWeight(.medium)
                            Text("\(shortDate(s.day)) · \(s.draft.category.rawValue) · «\(s.raw)»").font(.caption).foregroundStyle(.secondary).lineLimit(1).help(s.raw)
                        }
                        Spacer()
                        Button("Añadir") { store.addRenta(s.draft, note: "[[\(DayKey.string(s.day))]]") }
                        Button("Revisar") { review = RentaReview(text: s.raw, day: s.day, context: s.draft.category.rawValue, note: "[[\(DayKey.string(s.day))]]") }.help("Pasa la frase arriba para corregir la fecha, la categoría o las cuotas")
                        Button { ignoredRaw = (ignored.union([s.id])).sorted().joined(separator: "\n") } label: { Image(systemName: "xmark").accessibilityLabel("No es para la renta") }
                            .buttonStyle(.borderless).foregroundStyle(.secondary).help("No es para la renta")
                    }
                    .controlSize(.small)
                }
                if list.count > 8 { Text("y \(list.count - 8) más").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

// MARK: - Lo del año pasado

private struct RentaMissingCard: View {
    @Environment(Store.self) private var store
    let year: Int
    @Binding var review: RentaReview?
    @AppStorage("rentaSkipped") private var skippedRaw = ""

    var body: some View {
        let skipped = Set(skippedRaw.split(separator: "\n").map(String.init))
        let list = store.rentas[year - 1].map { RentaMissing.find(previous: $0, current: store.rentas[year] ?? RentaData(year: year)) }?.filter { !skipped.contains($0.id) } ?? []
        if !list.isEmpty {
            Card(title: "El año pasado sí lo apuntaste", icon: "clock.arrow.circlepath", info: "Gastos de \(String(year - 1)) que por estas fechas ya tenías y en \(String(year)) no están. Las derramas terminadas no salen.") {
                ForEach(list.prefix(8)) { m in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(MDParser.plain(m.concept)).fontWeight(.medium).lineLimit(1)
                            Text("\(Renta.text(m.amount)) el \(DayKey.dmy(m.last))" + (m.category.isEmpty ? "" : " · \(m.category)")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Apuntar…") { review = RentaReview(text: m.phrase, day: m.day) }.help("Pasa la frase arriba para poner el importe de este año")
                        Button { skippedRaw = skipped.union([m.id]).sorted().joined(separator: "\n") } label: { Image(systemName: "xmark").accessibilityLabel("Este año no") }
                            .buttonStyle(.borderless).foregroundStyle(.secondary).help("Este año no")
                    }
                    .controlSize(.small)
                }
                if list.count > 8 { Text("y \(list.count - 8) más").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

// MARK: - Una línea

private struct RentaRow: View {
    @Environment(Store.self) private var store
    let entry: RentaEntry
    let year: Int
    let today: Date
    let edit: () -> Void
    @State private var target = false

    var body: some View {
        let future = (entry.date ?? today) > today
        HStack(spacing: 10) {
            Text(entry.date.map(shortDate) ?? "sin fecha").font(.callout).monospacedDigit().foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
            Text(MDParser.plain(entry.concept)).lineLimit(1).help(MDParser.plain(entry.concept + (entry.note.isEmpty ? "" : " · " + entry.note)))
            if future { Text("por pagar").font(.caption).foregroundStyle(.secondary) }
            Spacer()
            if let r = entry.receiptName {
                Button { open(r) } label: { Label("Ver", systemImage: "paperclip") }.buttonStyle(.accentLink).font(.callout).help(r)
            } else if !future {
                Button { pick() } label: { Label("Factura", systemImage: "paperclip.badge.ellipsis") }.buttonStyle(.borderless).foregroundStyle(Brand.warn).font(.callout)
                    .help("Elige la factura o el recibo, o arrástralo a esta línea")
            }
            Text(Renta.text(entry.amount)).monospacedDigit().frame(minWidth: 84, alignment: .trailing)
            EditButton(action: edit)
        }
        .padding(.vertical, 2).padding(.horizontal, 4)
        .background(target ? Brand.accent.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: Brand.radiusSmall))
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            guard let u = urls.first(where: \.isFileURL) else { return false }
            store.attachReceipt(u, to: entry, year: year)
            return true
        } isTargeted: { target = $0 }
        .contextMenu {
            Menu("Categoría") { ForEach(RentaCategory.allCases) { c in Button(c.rawValue) { store.setRenta(entry, year: year, column: "Categoría", value: c.rawValue) } } }
            Button(entry.receiptName == nil ? "Añadir factura…" : "Cambiar factura…") { pick() }
            Button("Repetir hoy") {
                store.addRenta(RentaDraft(concept: entry.baseConcept, amount: entry.amount, date: today, category: RentaCategory.named(entry.category) ?? .otros))
            }
            Button("Editar…", action: edit)
        }
    }

    private func open(_ name: String) {
        if let u = store.attachmentURL(name) { NSWorkspace.shared.open(u) } else { store.message = "No encuentro «\(name)» en tu carpeta." }
    }

    private func pick() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf, .image]
        panel.message = "Elige la factura o el recibo de «\(entry.concept)»"
        guard panel.runModal() == .OK, let u = panel.url else { return }
        store.attachReceipt(u, to: entry, year: year)
    }
}
