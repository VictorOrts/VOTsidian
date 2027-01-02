import AppKit
import SwiftUI

// Deshacer en los `TextEditor`: en macOS 27, ⌘Z cambia el campo de AppKit que hay debajo, pero no avisa a SwiftUI. El texto
// enlazado se quedaba como estaba: en Notas ⌘Z no hacía nada y en la nota del día se veía un texto y se guardaba otro.

extension View {
    /// Para un `TextEditor`: lo que se deshace o rehace con ⌘Z llega a `text`. `owner` es de quién es el texto (la nota, el día):
    /// al cambiar, o si el texto cambia sin teclearlo (otra nota, la barra de formato, iCloud), se olvida lo que se podía deshacer.
    /// Esos pasos guardan posiciones del texto de antes, y aplicarlos al nuevo borraría letras de otro sitio.
    func undoReaches(_ text: Binding<String>, of owner: String = "") -> some View {
        background { EditorUndoSync(text: text, owner: owner).frame(width: 0, height: 0).accessibilityHidden(true) }
    }
}

private struct EditorUndoSync: NSViewRepresentable {
    @Binding var text: String
    let owner: String

    func makeNSView(context: Context) -> Probe { Probe(text: text, owner: owner) }

    func updateNSView(_ v: Probe, context: Context) {
        v.onUndo = { text = $0 }
        if owner != v.owner || text != v.known { v.window?.undoManager?.removeAllActions() }
        v.owner = owner
        v.known = text
    }

    /// Vista invisible junto al editor: desde ella se encuentra su `NSTextView`.
    final class Probe: NSView {
        var owner: String
        /// El último texto que salió del editor. Si el enlazado es otro, no lo ha cambiado quien escribe.
        var known: String
        var onUndo: (String) -> Void = { _ in }

        init(text: String, owner: String) {
            known = text
            self.owner = owner
            super.init(frame: .zero)
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(typed), name: NSText.didChangeNotification, object: nil)
            center.addObserver(self, selector: #selector(undone), name: .NSUndoManagerDidUndoChange, object: nil)
            center.addObserver(self, selector: #selector(undone), name: .NSUndoManagerDidRedoChange, object: nil)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("sin storyboard") }

        /// El editor más cercano subiendo desde aquí; nunca el campo que AppKit presta a los `TextField`.
        private var editor: NSTextView? {
            func find(_ v: NSView) -> NSTextView? {
                if let t = v as? NSTextView { return t.isFieldEditor ? nil : t }
                for child in v.subviews { if let t = find(child) { return t } }
                return nil
            }
            var v = superview
            while let here = v {
                if let t = find(here) { return t }
                v = here.superview
            }
            return nil
        }

        @objc private func typed(_ n: Notification) {
            guard let t = n.object as? NSTextView, !t.isFieldEditor, t.window === window, t === editor else { return }
            known = t.string
        }

        @objc private func undone(_ n: Notification) {
            guard let window, n.object as? UndoManager === window.undoManager, let t = editor, t.string != known else { return }
            known = t.string
            onUndo(known)
        }
    }
}
