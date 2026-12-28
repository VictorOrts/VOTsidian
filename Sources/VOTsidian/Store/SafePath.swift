import Foundation

/// Nombres y rutas que llegan de fuera (una plantilla, un lienzo, un enlace, lo que se teclea): que no salgan de la carpeta de
/// notas ni creen archivos que luego no se ven.
enum SafePath {
    /// ¿Es una ruta relativa que se queda dentro de la carpeta? Una con «..» puede acabar en cualquier sitio del disco.
    static func isInside(_ rel: String) -> Bool {
        // El caso normal, sin mirar trozo a trozo: se pregunta en cada lectura.
        guard rel.contains("..") else { return !rel.contains("\0") }
        return !rel.split(separator: "/").contains("..") && !rel.contains("\0")
    }

    /// Un nombre de archivo a partir de lo que se escribe: sin «/» ni «:» (separan carpetas), en una línea y sin puntos delante,
    /// que lo dejarían oculto. `""` si no queda nada.
    static func name(_ s: String) -> String {
        let flat = Edit.oneLine(s).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").replacingOccurrences(of: "\0", with: "")
        return String(flat.trimmingCharacters(in: .whitespaces).drop { $0 == "." || $0 == " " })
    }
}
