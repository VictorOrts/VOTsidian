import Foundation

// MARK: - Peso

/// Como mucho `limit` puntos repartidos por igual, siempre con el primero y el último: una gráfica de mil pesajes se ve igual
/// con unos cientos, y se dibuja mucho más deprisa.
func thinned<T>(_ items: [T], to limit: Int) -> [T] {
    guard items.count > limit, limit > 1 else { return items }
    let step = Double(items.count - 1) / Double(limit - 1)
    return (0..<limit).map { items[Int((Double($0) * step).rounded())] }
}

/// Como `thinned`, pero en cada tramo se queda con el pesaje más bajo y el más alto: un pico de un solo día no desaparece
/// de la gráfica al dibujar menos puntos.
func thinnedKeepingExtremes(_ records: [WeightRecord], to limit: Int) -> [WeightRecord] {
    guard records.count > limit, limit >= 4 else { return records }
    let buckets = (limit - 2) / 2
    let inner = records.dropFirst().dropLast()
    let size = Double(inner.count) / Double(buckets)
    var out = [records[0]]
    for b in 0..<buckets {
        let lo = inner.startIndex + Int((Double(b) * size).rounded(.down))
        let hi = min(inner.endIndex, inner.startIndex + Int((Double(b + 1) * size).rounded(.down)))
        guard lo < hi else { continue }
        let slice = records[lo..<hi]
        let low = slice.min { $0.kg < $1.kg }!, high = slice.max { $0.kg < $1.kg }!
        out += low.date <= high.date ? (low.id == high.id ? [low] : [low, high]) : [high, low]
    }
    out.append(records[records.count - 1])
    return out
}

struct WeightRecord: Identifiable, Equatable {
    var date: Date
    var kg: Double
    var note: String
    var line = -1
    var id: Date { date }
}

struct WeightProjection: Equatable {
    var date: Date
    var earliest: Date
    var latest: Date
    var ratePerMonth: Double
}

struct WeightData: Equatable {
    var initialKg = 0.0
    var goalKg = 0.0
    var start: Date?
    var records: [WeightRecord] = []

    var last: WeightRecord? { records.last }
    var previous: WeightRecord? { records.count > 1 ? records[records.count - 2] : nil }
    var lostKg: Double? { last.map { initialKg - $0.kg } }
    /// Sin `objetivo_peso_kg` en la nota no hay meta: nada de «faltan», progreso ni fecha de llegada.
    var hasGoal: Bool { goalKg > 0 }
    /// El objetivo está por encima del peso de partida: se quiere subir (ganar músculo, recuperar peso), no bajar.
    var gaining: Bool { hasGoal && goalKg > initialKg }
    /// Lo avanzado desde el principio, en la dirección del objetivo (positivo = bien).
    var achievedKg: Double? { last.map { gaining ? $0.kg - initialKg : initialKg - $0.kg } }
    /// «perdidos» o «ganados», para acompañar a `achievedKg`.
    var achievedWord: String { gaining ? "ganados" : "perdidos" }
    /// Un cambio de peso va en la buena dirección (bajar si se quiere bajar; subir si se quiere subir).
    func isGood(_ delta: Double) -> Bool { gaining ? delta >= 0 : delta <= 0 }
    /// El primer pesaje que llegó a `kg`, bajando o subiendo según el objetivo.
    func reached(_ kg: Double) -> WeightRecord? { records.first { gaining ? $0.kg >= kg : $0.kg <= kg } }
    /// Un hito que queda antes del objetivo, en la dirección en la que se va.
    func isBeforeGoal(_ kg: Double) -> Bool { gaining ? kg < goalKg : kg > goalKg }
    /// Días que faltan para `kg` al ritmo `rate` (kg al mes); `nil` si se va en la otra dirección o es dentro de un siglo.
    func daysTo(_ kg: Double, rate: Double?) -> Int? {
        guard let last, let rate, rate != 0, isGood(rate), let days = MD.int((kg - last.kg) / rate * 30.4), (0...36_500).contains(days) else { return nil }
        return days
    }
    var remainingKg: Double? { hasGoal ? last.map { gaining ? max(0, goalKg - $0.kg) : max(0, $0.kg - goalKg) } : nil }
    /// «faltan 4,5 kg» u «objetivo conseguido»; `nil` sin objetivo o sin pesajes.
    var remainingText: String? { remainingKg.map { $0 > 0 ? "faltan \(fmt($0)) kg" : "objetivo conseguido" } }
    var progress: Double {
        guard hasGoal, let l = last, initialKg != goalKg else { return 0 }
        return min(1, max(0, (l.kg - initialKg) / (goalKg - initialKg)))
    }

    /// kg por mes entre el primer registro dentro de `window` días y el último.
    func ratePerMonth(window days: Int? = nil) -> Double? {
        guard let l = last else { return nil }
        let pool = days.map { d in records.filter { DayKey.days(from: $0.date, to: l.date) <= d } } ?? records
        guard let f = pool.first, pool.count > 1 else { return nil }
        let span = Double(DayKey.days(from: f.date, to: l.date))
        return span > 0 ? (l.kg - f.kg) / span * 30.4 : nil
    }

    /// La tendencia (media de 30 días) calculada una vez al leer la nota: la pantalla la pide varias veces al pintarse.
    var trendCache: [WeightRecord]?

    /// Media móvil exponencial por tiempo: cada registro pesa según los días desde el anterior.
    /// Con pesajes espaciados (mensuales) un solo valor atípico no mueve tanto la tendencia.
    func smoothed(halfLifeDays: Double = 30) -> [WeightRecord] {
        if halfLifeDays == 30, let c = trendCache, c.count == records.count { return c }
        guard var cur = records.first?.kg else { return [] }
        var out: [WeightRecord] = []
        for (i, r) in records.enumerated() {
            if i > 0 {
                let gap = Double(max(1, DayKey.days(from: records[i - 1].date, to: r.date)))
                let a = 1 - pow(0.5, gap / halfLifeDays)
                cur += a * (r.kg - cur)
            }
            var s = r
            s.kg = cur
            out.append(s)
        }
        return out
    }

    /// Días hasta el objetivo a ese ritmo, o `nil` si pasa de un siglo: con un ritmo casi cero (años con el mismo peso, la
    /// tendencia suavizada se acerca sin llegar) la cuenta pasaba de `Int.max` y cerraba la app.
    func daysToGoal(at ratePerMonth: Double) -> Int? {
        guard let l = last, ratePerMonth != 0, let d = MD.int(abs(goalKg - l.kg) / abs(ratePerMonth) * 30.4), d <= 36_500 else { return nil }
        return d
    }

    /// Fecha estimada de llegada al objetivo sobre la tendencia suavizada: la central usa los últimos 4 meses;
    /// el rango va del ritmo más rápido al más lento entre 2 meses, 4 meses y todo el historial (solo los que van hacia
    /// el objetivo: bajando si se quiere bajar, subiendo si se quiere subir).
    func projection() -> WeightProjection? {
        guard hasGoal, let l = last, (remainingKg ?? 0) > 0, records.count > 1 else { return nil }
        var trend = self
        trend.records = smoothed()
        let rates = [60, 120, nil].compactMap { trend.ratePerMonth(window: $0) }.filter { $0 != 0 && isGood($0) }
        guard let fast = rates.max(by: { abs($0) < abs($1) }), let slow = rates.min(by: { abs($0) < abs($1) }) else { return nil }
        let central = trend.ratePerMonth(window: 120).flatMap { $0 != 0 && isGood($0) ? $0 : nil } ?? rates.sorted()[rates.count / 2]
        func date(_ r: Double) -> Date? { daysToGoal(at: r).map { DayKey.adding(days: $0, to: l.date) } }
        guard let middle = date(central), let earliest = date(fast) else { return nil }
        return WeightProjection(date: middle, earliest: earliest, latest: date(slow) ?? middle, ratePerMonth: central)
    }
}

// MARK: - Medicación

/// Una toma o un pinchazo del registro de medicación.
struct Dose: Identifiable, Equatable {
    var date: Date
    var dose: String
    var site: String
    var note: String
    var line = -1
    /// Medicamento de la toma (en las notas de antes, el único que había).
    var med = ""
    /// La línea tal cual, para borrarla aunque la tabla haya cambiado.
    var raw = ""
    var id: String { "\(line)|\(DayKey.string(date))" }
    var mg: Double? { MD.number(dose) }
}

// MARK: - Mascota

struct MascotaVisit: Identifiable, Equatable {
    var date: Date
    var tipo: String
    var detalle: String
    var proxima: Date?
    var coste: String
    var line = -1
    var id: String { DayKey.string(date) + tipo + String(line) }
}

struct MascotaData: Equatable {
    var name = "Mascota"
    var birth: Date?
    var food = ""
    var visits: [MascotaVisit] = []

    var upcoming: [(date: Date, title: String)] {
        visits.compactMap { v in v.proxima.map { ($0, v.tipo.isEmpty ? (v.detalle.isEmpty ? "Revisión" : v.detalle) : v.tipo) } }
            .filter { $0.0 >= DayKey.today() }.sorted { $0.0 < $1.0 }
    }

    var overdue: [(date: Date, title: String)] {
        visits.compactMap { v -> (Date, String)? in
            guard let p = v.proxima, p < DayKey.today() else { return nil }
            let done = visits.contains { $0.tipo == v.tipo && $0.date >= p }
            return done ? nil : (p, v.tipo.isEmpty ? "Revisión" : v.tipo)
        }
    }

    var ageText: String? { age(on: DayKey.today()) }

    /// «3 años y 1 mes», «1 año», «5 meses»; `nil` sin fecha de nacimiento o si aún no ha llegado.
    func age(on day: Date) -> String? {
        guard let b = birth, b <= day else { return nil }
        let c = DayKey.calendar().dateComponents([.year, .month], from: b, to: day)
        let y = c.year ?? 0, m = c.month ?? 0
        return [y > 0 ? plural(y, "año", "años") : nil, m > 0 || y == 0 ? plural(m, "mes", "meses") : nil].compactMap { $0 }.joined(separator: " y ")
    }
}

// MARK: - Tareas

struct TaskItem: Identifiable, Equatable {
    var file: String
    var line: Int
    var raw: String
    var text: String
    var due: Date?
    var scheduled: Date?
    var done: Bool
    var completed: Date? = nil
    var recurrence: String? = nil
    var priority = 0   // 3 alta ⏫ · 2 media 🔼 · 1 baja 🔽
    /// Hora (minutos desde medianoche), escrita como `⏰ 17:30` detrás de la fecha. Sin ella, es de día completo.
    var time: Int? = nil
    /// `🔕` en la línea: sale en la app, pero no va a Calendar ni a las notificaciones de macOS.
    var muted = false
    /// Lo que se calcula que dura (minutos), escrito como `⏱ 1h30m`. Da la altura del bloque en «Mi día» y el final del evento en Calendar.
    var duration: Int? = nil
    /// Subtarea: la línea de la tarea de la que cuelga (la casilla con menos sangría de encima).
    var parent: Int? = nil
    /// Subtareas hechas y totales, a cualquier profundidad.
    var subDone = 0, subTotal = 0
    /// Sin fecha propia y con la tarea madre pendiente: se ve dentro de ella y no suelta en las listas.
    var nested = false
    var id: String { "\(file):\(line)" }
    var noteName: String { (file as NSString).lastPathComponent.replacingOccurrences(of: ".md", with: "") }
}

// MARK: - Revisión semanal

struct HabitDef: Equatable, Identifiable {
    var name: String
    var criterion = ""
    var id: String { name }
}

struct HabitWeek: Equatable {
    var name: String
    var days: [Bool]
    var criterion = ""
    var count: Int { days.filter { $0 }.count }
}

struct WeekReview: Equatable {
    var key: String
    var exists = false
    var habits: [HabitWeek] = []

    var totalDone: Int { habits.reduce(0) { $0 + $1.count } }
    var totalPossible: Int { habits.count * 7 }

    /// Días de la semana que ya cuentan: los pasados y, si ya se ha marcado algo, hoy. Así la semana en curso no sale
    /// baja solo por los días que aún no han llegado.
    func elapsedDays(today: Date) -> Int {
        guard let monday = DayKey.monday(ofWeek: key) else { return 7 }
        let past = min(max(DayKey.days(from: monday, to: today), 0), 7)
        return past < 7 && habits.contains { $0.days[past] } ? past + 1 : past
    }

    /// Hábitos cumplidos y posibles en los días que ya cuentan.
    func progress(today: Date) -> (done: Int, possible: Int) {
        let n = elapsedDays(today: today)
        return (habits.reduce(0) { $0 + $1.days.prefix(n).filter { $0 }.count }, habits.count * n)
    }

    /// Cumplimiento de 0 a 1, o `nil` si todavía no hay nada que contar.
    func rate(today: Date) -> Double? {
        let p = progress(today: today)
        return p.possible > 0 ? Double(p.done) / Double(p.possible) : nil
    }

    /// Semanas seguidas con el 80 % o más, contando hacia atrás desde `key`. La que está en curso no corta la racha si aún no
    /// llega; una semana sin nota, sí.
    static func streak(_ reviews: [String: WeekReview], upTo key: String, today: Date) -> Int {
        guard var monday = DayKey.monday(ofWeek: key) else { return 0 }
        let current = DayKey.weekKey(today)
        var n = 0
        while true {
            let k = DayKey.weekKey(monday)
            // Sobre los siete días: el lunes, con todo marcado, la semana aún no está ganada.
            if let r = reviews[k], r.totalPossible > 0, Double(r.totalDone) / Double(r.totalPossible) >= 0.8 { n += 1 } else if k != current { return n }
            monday = DayKey.adding(days: -7, to: monday)
        }
    }

    /// Posición de un día en la semana, de lunes (0) a domingo (6).
    static func index(of day: Date) -> Int { (DayKey.calendar().component(.weekday, from: day) + 5) % 7 }

    /// Días de los siete anteriores a `today` con nota de su semana y ningún hábito marcado, del más antiguo al más nuevo. Los de
    /// antes de la primera marca no cuentan: aún no se usaban los hábitos.
    static func gaps(_ reviews: [String: WeekReview], today: Date) -> [Date] {
        guard let key = reviews.filter({ $0.value.totalDone > 0 }).keys.min(), let monday = DayKey.monday(ofWeek: key),
              let i = (0..<7).first(where: { i in reviews[key]!.habits.contains { $0.days[i] } }) else { return [] }
        let first = DayKey.adding(days: i, to: monday)
        return (1...7).reversed().map { DayKey.adding(days: -$0, to: today) }.filter { d in
            guard d > first, let r = reviews[DayKey.weekKey(d)], !r.habits.isEmpty else { return false }
            return r.habits.allSatisfy { !$0.days[index(of: d)] }
        }
    }
}

// MARK: - Plan nutricional y proyecto

struct PlanData: Equatable {
    var kcal = 0.0, protein = 0.0, carbs = 0.0, fat = 0.0
    var meals: [[String]] = []
    var mealLines: [Int] = []
}

struct Milestone: Identifiable, Equatable {
    var name: String
    var kg: Double
    var markedDone: Bool
    var line = -1
    var id: String { name }
}
