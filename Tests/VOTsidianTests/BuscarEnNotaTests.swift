import AppKit
import SwiftUI
import Testing
@testable import VOTsidian

// El editor de Notas de verdad, en una ventana: buscar y reemplazar (la barra del sistema) y deshacer.

@MainActor private func settle(_ seconds: Double = 0.3) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

/// Cierra el paso de deshacer en curso, como hace AppKit al acabar cada evento (en un test no hay eventos).
@MainActor private func endStep(_ w: NSWindow) {
    settle()
    while let u = w.undoManager, u.groupingLevel > 0 { u.endUndoGrouping() }
}

@MainActor private func views(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(views) }

@MainActor private func textView(_ w: NSWindow) -> NSTextView? {
    w.contentView.flatMap { views($0).compactMap { $0 as? NSTextView }.first { !$0.isFieldEditor } }
}

@Observable @MainActor private final class Box {
    var text: String
    var owner = "a"
    init(_ t: String) { text = t }
}

private struct Host: View {
    @Bindable var box: Box
    @State private var selection: TextSelection?
    var body: some View {
        TextEditor(text: $box.text, selection: $selection).undoReaches($box.text, of: box.owner).frame(width: 500, height: 300)
    }
}

@MainActor private func window<V: View>(_ v: V, _ size: CGSize) -> NSWindow {
    _ = NSApplication.shared
    let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false
    w.contentView = NSHostingView(rootView: v)
    w.orderFrontRegardless()
    settle(0.6)
    return w
}

@MainActor private func act(_ t: NSTextView, _ a: NSTextFinder.Action) {
    let item = NSMenuItem()
    item.tag = a.rawValue
    t.performTextFinderAction(item)
}

@Suite(.serialized) @MainActor struct BuscarEnNotaTests {
    @Test func undoAndRedoReachTheText() throws {
        let box = Box("uno dos")
        let w = window(Host(box: box), CGSize(width: 500, height: 300))
        defer { w.orderOut(nil) }
        let t = try #require(textView(w))
        t.insertText("X", replacementRange: NSRange(location: 0, length: 0)); endStep(w)
        #expect(box.text == "Xuno dos")
        w.undoManager?.undo(); settle()
        #expect(box.text == "uno dos")
        #expect(t.string == "uno dos")
        w.undoManager?.redo(); settle()
        #expect(box.text == "Xuno dos")
        #expect(t.string == "Xuno dos")
    }

    /// Lo tecleado en una nota no se deshace sobre otra, tampoco si las dos tienen el mismo texto.
    @Test func undoNeverTouchesAnotherText() throws {
        for next in ["otra nota", "Xuno"] {
            let box = Box("uno")
            let w = window(Host(box: box), CGSize(width: 500, height: 300))
            defer { w.orderOut(nil) }
            let t = try #require(textView(w))
            t.insertText("X", replacementRange: NSRange(location: 0, length: 0)); endStep(w)
            #expect(box.text == "Xuno")
            box.text = next
            box.owner = "b"
            settle()
            #expect(w.undoManager?.canUndo == false)
            w.undoManager?.undo(); settle()
            #expect(box.text == next)
            #expect(t.string == next)
        }
    }

    /// ⌘F al leer pasa a editar y abre la barra; «Reemplazar todo» se guarda en la nota y ⌘Z lo devuelve.
    @Test func findAndReplaceInANote() throws {
        for key in ["openTabs", "activeTab", "recentNotes"] { UserDefaults.standard.removeObject(forKey: key) }
        let store = Store(root: try syntheticVault())
        let rel = "Notas/Buscar.md", original = "# Buscar\n\nzorro y zorro\n\n- [ ] ver el zorro\n"
        try original.write(to: store.url(rel), atomically: true, encoding: .utf8)
        store.reload()
        store.pendingNote = rel
        let w = window(NotasView().environment(store), CGSize(width: 1000, height: 700))
        defer { w.orderOut(nil) }
        #expect(textView(w) == nil)   // leyendo

        func command(_ c: String) throws {
            let e = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: w.windowNumber,
                                                  context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: 0))
            #expect(w.performKeyEquivalent(with: e), "⌘\(c) no hace nada")
            settle(1)
        }
        try command("f")
        let t = try #require(textView(w))
        #expect(t.string == original)
        #expect(t.enclosingScrollView?.isFindBarVisible == true)

        // Lo buscado va por el portapapeles de búsqueda del sistema: se deja como estaba.
        let board = NSPasteboard(name: .find), before = board.string(forType: .string)
        defer { board.clearContents(); if let before { board.setString(before, forType: .string) } }
        board.clearContents()
        board.setString("zorro", forType: .string)
        act(t, .showReplaceInterface); settle()
        act(t, .replaceAll); endStep(w)
        let replaced = original.replacingOccurrences(of: "zorro", with: "")
        #expect(t.string == replaced)
        try command("s")
        #expect(store.read(rel) == replaced)
        w.undoManager?.undo(); settle()
        try command("s")
        #expect(t.string == original)
        #expect(store.read(rel) == original)
    }
}
