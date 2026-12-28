import Foundation
import Security

/// Contraseña de las copias cifradas, guardada en el Llavero de macOS.
enum BackupKeychain {
    private static let service = "VOTsidian.copias"
    private static let account = "contraseña"

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    static func load() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ password: String) -> Bool {
        // Primero cambiarla: borrar y añadir perdía la de antes si añadir fallaba, y con ella las copias ya cifradas.
        let value = [kSecValueData as String: Data(password.utf8)]
        let status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        var q = query
        q.merge(value) { $1 }
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func delete() { SecItemDelete(query as CFDictionary) }
}

/// Copias cifradas: imagen de disco `.dmg` con AES-256 (hdiutil). Se abre con doble clic en Finder y la contraseña, sin necesitar la app.
enum EncryptedBackup {
    static let ext = "dmg"

    /// Crea la imagen en un archivo temporal y la renombra al final, como `copyVault`.
    nonisolated static func create(from src: URL, to dest: URL, password: String) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard !fm.fileExists(atPath: dest.path) else { return true }
        let partial = dest.deletingLastPathComponent().appendingPathComponent(".\(dest.deletingPathExtension().lastPathComponent).partial.\(ext)")
        try? fm.removeItem(at: partial)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        p.arguments = ["create", "-srcfolder", src.path, "-volname", "VOTsidian", "-encryption", "AES-256", "-stdinpass", "-format", "UDZO", "-ov", partial.path]
        let input = Pipe()
        p.standardInput = input
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            try input.fileHandleForWriting.write(contentsOf: Data(password.utf8))
            try input.fileHandleForWriting.close()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { try? fm.removeItem(at: partial); return false }
            try fm.moveItem(at: partial, to: dest)
            return true
        } catch { try? fm.removeItem(at: partial); return false }
    }

    /// Monta la imagen en solo lectura, sin que aparezca en Finder. Devuelve dónde, o `nil` si la contraseña no vale.
    nonisolated static func attach(_ image: URL, password: String) -> URL? {
        let fm = FileManager.default
        let mount = fm.temporaryDirectory.appendingPathComponent("votsidian-copia-\(UUID().uuidString)")
        try? fm.createDirectory(at: mount, withIntermediateDirectories: true)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        p.arguments = ["attach", "-stdinpass", "-nobrowse", "-readonly", "-noverify", "-mountpoint", mount.path, image.path]
        let input = Pipe()
        p.standardInput = input
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            try input.fileHandleForWriting.write(contentsOf: Data(password.utf8))
            try input.fileHandleForWriting.close()
            p.waitUntilExit()
        } catch { try? fm.removeItem(at: mount); return nil }
        guard p.terminationStatus == 0 else { try? fm.removeItem(at: mount); return nil }
        return mount
    }

    nonisolated static func detach(_ mount: URL) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        p.arguments = ["detach", mount.path, "-force"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        // Esperar a un proceso que no llegó a empezar cierra la app.
        do { try p.run(); p.waitUntilExit() } catch { Log.backups.error("No se pudo desmontar una copia: \(error.localizedDescription, privacy: .public)") }
        rmdir(mount.path)   // solo si quedó vacía: si sigue montada, no se borra nada de dentro
    }
}
