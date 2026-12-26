import AppKit
import Quartz

@MainActor
final class FilePreview: NSObject, NSWindowDelegate {
    var willPresent: (() -> Void)?
    var didDismiss: (() -> Void)?
    var onError: ((String) -> Void)?
    private var panel: PreviewPanel?

    func bringForward() -> Bool {
        guard let panel else { return false }
        panel.makeKeyAndOrderFront(nil)
        return true
    }

    func present(_ items: [DesktopItem]) {
        guard !items.isEmpty, !bringForward() else { return }
        let panel = PreviewPanel(items: items)
        panel.delegate = self
        panel.onError = onError
        self.panel = panel
        willPresent?()
        NSApp.activate(ignoringOtherApps: true)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        panel.showItem(at: 0)
    }

    // Another process may replace a selected file while Quick Look is open.
    static func previewURL(for item: DesktopItem) -> URL? {
        guard item.url.isFileURL, let identity = item.fileIdentity, identity == FileIdentity(item.url),
              FileManager.default.isReadableFile(atPath: item.url.path) else { return nil }
        return item.url
    }

    func windowWillClose(_ notification: Notification) {
        guard let panel, notification.object as? NSWindow === panel else { return }
        self.panel = nil
        DispatchQueue.main.async { [weak self] in self?.didDismiss?() }
    }
}

private final class PreviewPanel: NSPanel {
    private let items: [DesktopItem]
    private var index = 0
    private let previous = NSButton()
    private let next = NSButton()
    var onError: ((String) -> Void)?

    init(items: [DesktopItem]) {
        self.items = items
        let frame = NSRect(x: 0, y: 0, width: 720, height: 520)
        super.init(contentRect: frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        setAccessibilityIdentifier("desktop.preview.panel")
        contentView = QLPreviewView(frame: frame, style: .normal)
        contentMinSize = NSSize(width: 320, height: 240)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false

        if items.count > 1 {
            for (button, symbol, label, id) in [
                (previous, "chevron.left", String(localized: "Previous Item"), "desktop.preview.previous"),
                (next, "chevron.right", String(localized: "Next Item"), "desktop.preview.next")
            ] {
                button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
                button.imagePosition = .imageOnly
                button.toolTip = label
                button.setAccessibilityLabel(label)
                button.setAccessibilityIdentifier(id)
                button.target = self
                button.action = #selector(step)
            }
            let controls = NSTitlebarAccessoryViewController()
            controls.layoutAttribute = .right
            controls.view = NSStackView(views: [previous, next])
            controls.view.setFrameSize(controls.view.fittingSize)
            addTitlebarAccessoryViewController(controls)
        }
    }

    @objc private func step(_ sender: NSButton) {
        showItem(at: index + (sender === next ? 1 : -1))
    }

    func showItem(at position: Int) {
        guard items.indices.contains(position) else { return }
        let item = items[position]
        guard let url = FilePreview.previewURL(for: item) else {
            onError?(DesktopAccess.AccessError.changedItem.localizedDescription)
            close()
            return
        }
        index = position
        title = item.name
        previous.isEnabled = index > 0
        next.isEnabled = index + 1 < items.count
        (contentView as? QLPreviewView)?.previewItem = url as NSURL
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
            switch event.keyCode {
            case 49, 53: close(); return
            case 123 where items.count > 1: step(previous); return
            case 124 where items.count > 1: step(next); return
            default: break
            }
        }
        super.sendEvent(event)
    }
}
