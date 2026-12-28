import AppKit
import UniformTypeIdentifiers

/// Qué se abre sin preguntar al pulsar un enlace. Una nota o un lienzo pueden venir de otra persona: lo que abre archivos, otras
/// apps o programas pide permiso antes.
enum LinkPolicy {
    /// Web y correo.
    static func isWeb(_ url: URL) -> Bool { ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") }

    /// Adjuntos que ejecutan algo al abrirlos, o que llevan a otra parte.
    static func runsCode(_ file: URL) -> Bool {
        // Un enlace simbólico «factura.pdf» puede llevar a un programa: cuenta lo que se abre de verdad.
        let real = file.resolvingSymlinksInPath()
        return real.path != file.path && runsCode(named: real) || runsCode(named: file)
    }

    /// Extensiones que ejecutan algo, instalan algo o llevan a otra parte y no tienen un tipo de sistema que las delate.
    private static let risky: Set<String> = [
        "command", "tool", "terminal", "workflow", "action", "scpt", "scptd", "applescript", "osax", "jar", "app", "pkg", "mpkg", "xip",
        "dmg", "iso", "img", "cdr", "sparseimage", "sparsebundle", "smi", "fileloc", "inetloc", "webloc", "afploc", "ftploc", "vncloc", "url",
        "shortcut", "mobileconfig", "configprofile", "provisionprofile", "prefpane", "saver", "qlgenerator", "savedsearch", "kext", "plugin", "bundle"]

    private static func runsCode(named file: URL) -> Bool {
        let ext = file.pathExtension.lowercased()
        if risky.contains(ext) { return true }
        // Sin extensión, o con una que el sistema no conoce, decide el permiso de ejecución: con él, Finder lo abre en Terminal.
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext), !type.isDynamic else {
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isFolder), !isFolder.boolValue else { return false }
            return FileManager.default.isExecutableFile(atPath: file.path)
        }
        return [.executable, .script, .application, .diskImage].contains { type.conforms(to: $0) }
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
