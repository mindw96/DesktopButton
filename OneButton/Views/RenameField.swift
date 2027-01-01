import AppKit
import SwiftUI

struct RenameField: NSViewRepresentable {
    @Binding var name: String
    let isDirectory: Bool
    let cancel: () -> Void
    let submit: () -> Void

    static func initialSelection(_ name: String, isDirectory: Bool) -> NSRange {
        var end = name.endIndex
        if !isDirectory, let dot = name.lastIndex(of: "."), dot != name.startIndex,
           name.index(after: dot) != name.endIndex {
            end = dot
        }
        return NSRange(name.startIndex..<end, in: name)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> Input {
        let field = Input(string: name)
        field.delegate = context.coordinator
        field.isDirectory = isDirectory
        field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = true
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setAccessibilityIdentifier("desktop.rename.name")
        field.setAccessibilityLabel(String(localized: "Name"))
        return field
    }

    func updateNSView(_ field: Input, context: Context) {
        context.coordinator.owner = self
        // Leave the field editor's marked text and selection intact during Korean input.
        if field.currentEditor() == nil, field.stringValue != name { field.stringValue = name }
    }

    final class Input: NSTextField {
        var isDirectory = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window?.makeFirstResponder(self) == true else { return }
                self.currentEditor()?.selectedRange = RenameField.initialSelection(self.stringValue, isDirectory: self.isDirectory)
            }
        }

        // The menu bar app may have no Edit menu to route the standard shortcuts.
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, let editor = currentEditor() {
                switch event.charactersIgnoringModifiers {
                case "v": editor.paste(nil)
                case "c": editor.copy(nil)
                case "x": editor.cut(nil)
                case "a": editor.selectAll(nil)
                default: return super.performKeyEquivalent(with: event)
                }
                return true
            }
            return super.performKeyEquivalent(with: event)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var owner: RenameField
        init(_ owner: RenameField) { self.owner = owner }

        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { owner.name = field.stringValue }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)): owner.submit()
            case #selector(NSResponder.cancelOperation(_:)): owner.cancel()
            default: return false
            }
            return true
        }
    }
}
