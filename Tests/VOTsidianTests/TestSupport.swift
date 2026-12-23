import Foundation
import SwiftUI
import Testing
@testable import VOTsidian

let pesoFixture = """
---
tipo: control_peso
objetivo_peso_kg: 85
peso_inicial_kg: 120
fecha_inicio: 12/01/2026
---

# Peso

```dataviewjs
const x = "| 01/01/2020 | 999 |";
```

| Fecha      | Peso (kg) | Notas |
| :--------- | :-------: | :---- |
| 12/01/2026 |    120    | Inicio |
| 30/09/2026 |    101    | Sin cambios |
|            |           |       |

---
"""

let medicacionFixture = """
---
tipo: medicacion
nombre: Ozempic
cada_dias: 9
---
## Registro

| Fecha      | Dosis  | Zona    | Notas |
| ---------- | ------ | ------- | ----- |
| 2026-09-30 | 7,5 mg | Abdomen | |
| 2026-10-09 | 7,5 mg | Abdomen izquierdo | |
"""

let weekFixture = """
---
tipo: revision_semanal
---
## 1. Hábitos de la semana

| Hábito   |  L  |  M  |  X  |  J  |  V  |  S  |  D  |
| :------- | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| Proteína |  ✅  |     |     |     |     |     |     |
| Pasos    |     |     |     |     |     |     |     |

## 2. Mirar atrás
- **Logros:** Todo bien
- **Lo que no salió:** 

## 3. Semana siguiente
**Tres objetivos:**
1. Uno
2. 
3. 

**Fechas importantes:**
- Dentista el martes

---
"""


func tempVaultCopy(_ path: String) throws -> URL {
    let fm = FileManager.default
    let dest = fm.temporaryDirectory.appendingPathComponent("vault-\(UUID().uuidString)/Vault")
    try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
    try fm.copyItem(at: URL(fileURLWithPath: path), to: dest)
    // Los tests usan las rutas por defecto. Si la app tiene rutas propias (Ajustes → Módulos), en la copia esas notas
    // se mueven a las de por defecto, con lo que va junto a ellas («Menú y compra» junto al plan).
    let appID = ProcessInfo.processInfo.environment["VOT_APP_ID"] ?? "com.votsidian.app"
    let custom = (UserDefaults(suiteName: appID)?.dictionary(forKey: "vaultPathOverrides") as? [String: String]) ?? [:]
    let beside = ["plan": ["Menú y compra.md"]]
    for (key, rel) in custom {
        guard let target = VaultPath.defaults[key], target != rel, fm.fileExists(atPath: dest.appendingPathComponent(rel).path),
              !fm.fileExists(atPath: dest.appendingPathComponent(target).path) else { continue }
        let to = dest.appendingPathComponent(target)
        try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.moveItem(at: dest.appendingPathComponent(rel), to: to)
        for name in beside[key] ?? [] {
            let from = dest.appendingPathComponent(rel).deletingLastPathComponent().appendingPathComponent(name)
            let next = to.deletingLastPathComponent().appendingPathComponent(name)
            if fm.fileExists(atPath: from.path), !fm.fileExists(atPath: next.path) { try fm.moveItem(at: from, to: next) }
        }
    }
    return dest
}

// Integración opcional: VAULT_COPY=/ruta/a/copia swift test

let casaFixture = """
# Casa
## Reformas
| Qué             | Estancia         | Prioridad | Coste estimado | Cuándo | Estado |
| :-------------- | :--------------- | :-------: | -------------: | :----- | :----- |
| Puerta enrasada | Baño invitados   |   Alta    |           2000 |        | Idea   |
| Pintar techo    | Pasillo y cocina |   Media   |         1.000  |        |        |

## Compras
| Qué         | Estancia | Prioridad | Precio estimado | Dónde   | Estado |
| :---------- | :------- | :-------: | --------------: | :------ | :----- |
| Sofá cama   | Salón    |   Media   |             720 | Tienda  | Idea   |
|             |          |           |                 |         |        |

## Electrodomésticos
| Aparato | Marca |
| :--- | :--- |
| Horno | Bosch |
"""


@MainActor func undoVault() throws -> Store {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("vault-\(UUID().uuidString)/V")
    try FileManager.default.createDirectory(at: dir.appendingPathComponent(VaultPath.folder("peso")), withIntermediateDirectories: true)
    try pesoFixture.write(to: dir.appendingPathComponent(VaultPath.peso), atomically: true, encoding: .utf8)
    try "# A\nver [[B]]\n".write(to: dir.appendingPathComponent("A.md"), atomically: true, encoding: .utf8)
    try "# B\n".write(to: dir.appendingPathComponent("B.md"), atomically: true, encoding: .utf8)
    return Store(root: dir)
}


/// Vault mínimo con peso, medicación, Casa y una revisión, para probar pantallas sin depender de notas reales.

/// Día relativo a hoy, como AAAA-MM-DD.
func isoDay(_ offset: Int) -> String { DayKey.string(DayKey.adding(days: offset, to: DayKey.today())) }

let personasFixture = """
# Personas

| Persona | Relación | Cumpleaños | Última vez |
| :------ | :------- | :--------- | :--------- |
| Ana | amiga | 1990-05-12 | \(isoDay(-40)) |
| Marta | hermana | 1988-11-03 | \(isoDay(-3)) |
"""

/// Un apunte con justificante, otro sin él, una cuota futura y una categoría propia.
let rentaFixture = """
---
tipo: renta
presentada:
---

# Renta

## Gastos

| Fecha | Concepto | Categoría | Importe | Justificante | Notas |
| :---- | :------- | :-------- | ------: | :----------- | :---- |
| 2026-01-10 | IBI | IBI y tasas | 312,40 | [[ibi.pdf]] | |
| 2026-02-01 | Comunidad | Comunidad y derramas | 60,00 | | |
| 2099-02-01 | Derrama (2/4) | comunidad y derramas | 45,10 | | |
| 2026-03-01 | Raro | Cosas mías | 5 € | | |

## Papeles

| Papel | Lo tengo |
| :---- | :------: |
| Recibo del IBI | ✅ |
| Certificados | |
"""

let documentosFixture = """
# Documentos

## Identidad

| Documento | Caduca | Notas |
| :-------- | :----- | :---- |
| DNI | \(isoDay(25)) | |
| Pasaporte | \(isoDay(900)) | |
"""

/// Gata con una vacuna dentro de 20 días: sale en los avisos y en el calendario.
let mascotaFixture = """
---
tipo: mascota
nombre: Luna
nacimiento: 01/04/2022
---

# Luna

## Salud

| Fecha | Tipo | Detalle | Próxima | Coste |
| :---- | :--- | :------ | :------ | ----: |
| 2026-01-10 | Vacuna | Rabia | \(isoDay(20)) | 40 |
"""

/// Lienzo con grupo, tarjetas, una nota, un enlace y flechas (una con texto), como lo guarda Obsidian.
let canvasFixture = """
{
	"nodes":[
		{"id":"g1","type":"group","x":-40,"y":-80,"width":760,"height":360,"label":"Mudanza","color":"4"},
		{"id":"t1","type":"text","text":"# Antes\\n- Pedir presupuestos\\n- [x] Avisar al casero","x":0,"y":0,"width":260,"height":160},
		{"id":"t2","type":"text","text":"**Día D**\\nFurgoneta a las 9:00","x":380,"y":20,"width":260,"height":110,"color":"2"},
		{"id":"f1","type":"file","file":"Notas/A.md","x":380,"y":360,"width":280,"height":110},
		{"id":"l1","type":"link","url":"https://www.obsidian.md","x":0,"y":360,"width":260,"height":90,"extra":"se conserva"}
	],
	"edges":[
		{"id":"e1","fromNode":"t1","fromSide":"right","toNode":"t2","toSide":"left","label":"luego"},
		{"id":"e2","fromNode":"t2","toNode":"f1"},
		{"id":"e3","fromNode":"t1","toNode":"nadie"}
	]
}
"""

func syntheticVault() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("vault-\(UUID().uuidString)/V")
    let files = [VaultPath.peso: pesoFixture, VaultPath.medicacion: medicacionFixture, VaultPath.casa: casaFixture, VaultPath.mascota: mascotaFixture,
                 VaultPath.personas: personasFixture, VaultPath.documentos: documentosFixture, Renta.file(Renta.year(DayKey.today())): rentaFixture,
                 "\(VaultPath.revisiones)/Revisión semanal \(DayKey.weekKey(Date())).md": weekFixture,
                 "Notas/A.md": "# A\nver [[B]]\n", "Notas/B.md": "# B\ntexto\n", "Lienzos/Mudanza.canvas": canvasFixture]
    for (rel, text) in files {
        let url = dir.appendingPathComponent(rel)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }
    return dir
}
