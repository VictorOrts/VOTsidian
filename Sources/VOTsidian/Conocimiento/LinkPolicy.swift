import AppKit
import UniformTypeIdentifiers

/// Qué se abre sin preguntar al pulsar un enlace. Una nota o un lienzo pueden venir de otra persona: lo que abre archivos, otras
/// apps o programas pide permiso antes.
enum LinkPolicy {
    /// Web y correo.
    static func isWeb(_ url: URL) -> Bool { ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") }

    /// Adjuntos que ejecutan algo al abrirlos, o que llevan a otra parte.
    static func runsCode(_ file: URL) -> Bool {
        let ext = file.pathExtension.lowercased()
        // Algunos no tienen un tipo de sistema que los delate.
        if ["command", "tool", "terminal", "workflow", "action", "scpt", "scptd", "applescript", "jar", "pkg", "mpkg", "dmg", "app",
            "fileloc", "inetloc", "webloc", "shortcut", "mobileconfig", "prefpane"].contains(ext) { return true }
        guard let type = UTType(filenameExtension: ext) else { return ext.isEmpty && FileManager.default.isExecutableFile(atPath: file.path) }
        return type.conforms(to: .executable) || type.conforms(to: .script) || type.conforms(to: .application)
    }

    /// Enseña la dirección entera. «Cancelar» es el botón por defecto.
    @MainActor static func ask(_ url: URL) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = url.isFileURL ? "¿Abrir este archivo?" : "¿Abrir este enlace en otra app?"
        let address = url.isFileURL ? url.path : url.absoluteString
        alert.informativeText = "\(address.prefix(400))\n\nÁbrelo solo si te fías de quien escribió la nota: puede abrir otra app o ejecutar un programa."
        alert.addButton(withTitle: "Cancelar")
        alert.addButton(withTitle: "Abrir")
        return alert.runModal() == .alertSecondButtonReturn
    }
}
