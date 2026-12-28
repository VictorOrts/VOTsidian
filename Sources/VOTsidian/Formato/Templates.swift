import Foundation

enum Template {
    static func week(key: String, monday: Date, habits: [HabitDef]) -> String {
        let rows = habits.map { Edit.rowString([$0.name] + [String](repeating: "", count: 7) + [$0.criterion]) }.joined(separator: "\n")
        return #"""
        ---
        tipo: revision_semanal
        semana: "\#(key)"
        fecha: "\#(DayKey.string(monday))"
        tags:
          - revision
          - semanal
        ---

        # Revisión semanal \#(key)

        > Un ✅ en cada día cumplido. Se marcan en el panel Hoy, en Inicio o en la barra de menús.

        ## Hábitos de la semana

        | Hábito | L | M | X | J | V | S | D | Criterio |
        | :----- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :------- |
        \#(rows)

        ---
        [[Inbox]]
        """#
    }
}

enum NoteTemplates {
    static let names = ["En blanco", "Reforma o compra", "Proyecto", "Cita médica", "Evento"]

    static func defaultFolder(_ template: String) -> String {
        switch template {
        case "Reforma o compra": "Casa"
        case "Proyecto": "Proyectos"
        case "Cita médica": VaultPath.folder("medico")
        case "Evento": "Eventos"
        default: ""
        }
    }

    static func body(_ template: String, title: String, today: Date = Date()) -> String {
        let day = DayKey.string(today)
        switch template {
        case "Reforma o compra":
            return "---\ntipo: casa_item\ntipo_casa: Reforma\nestado: Idea\nprioridad: Media\ncoste:\ntags:\n  - casa\n---\n\n# \(title)\n\n## Detalle\n\n## Presupuestos\n\n## Tareas\n- [ ] \n\n---\n[[Casa]]\n"
        case "Proyecto":
            return "---\ntipo: proyecto\nestado: activo\narea:\ninicio: \(day)\nfecha_limite:\nprioridad: media\ntags:\n  - proyecto\n---\n\n# \(title)\n\n> [!INFO] Resultado esperado\n> \n\n## Siguientes acciones\n- [ ] \n"
        case "Cita médica":
            return "---\ntipo: cita_medica\nfecha: \(day)\nhora:\nespecialidad:\ntags:\n  - medico\n---\n\n# \(title)\n\n## Motivo\n\n## Resultado\n\n## Próximos pasos\n- [ ] \n\n---\n[[Médico]]\n"
        case "Evento":
            return "---\ntipo: evento\nestado: pendiente\nfecha_evento:\ntags:\n  - evento\n---\n\n# \(title)\n\n## Pendiente\n- [ ] \n"
        default:
            return "# \(title)\n\n"
        }
    }
}
