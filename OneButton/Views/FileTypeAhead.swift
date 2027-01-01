import SwiftUI

struct TypeAhead {
    private var prefix = ""
    private var lastKey: TimeInterval = 0

    mutating func match(_ key: String, at time: TimeInterval, in items: [DesktopItem]) -> DesktopItem? {
        guard key.count == 1, let character = key.first, character.isLetter || character.isNumber else { return nil }
        if time - lastKey > 0.9 { prefix = "" }
        lastKey = time
        prefix += key
        return items.first {
            $0.selectionKey != nil && $0.name.range(of: prefix, options: [.anchored, .caseInsensitive, .diacriticInsensitive],
                                                    locale: .current) != nil
        }
    }
}

// macOS 13 has no SwiftUI onKeyPress. Observe only key events in this focused file pane.
struct FileTypeAhead: NSViewRepresentable {
    let items: [DesktopItem]
    let select: (DesktopItem) -> Void

    func makeNSView(context: Context) -> KeyView { KeyView() }

    func updateNSView(_ view: KeyView, context: Context) { view.owner = self }

    final class KeyView: NSView {
        var owner: FileTypeAhead?
        private var monitor: Any?
        private var typeAhead = TypeAhead()

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window, event.window === window, window.isKeyWindow,
                      !(window.firstResponder is NSTextView),
                      event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
                      let owner, let key = event.characters,
                      let item = typeAhead.match(key, at: event.timestamp, in: owner.items) else { return event }
                owner.select(item)
                return nil
            }
        }
    }
}
