import AppKit
import ImageIO
import Quartz
import UniformTypeIdentifiers

@MainActor
final class FilePreview: NSObject, NSWindowDelegate {
    var willPresent: (() -> Void)?
    var didDismiss: (() -> Void)?
    var shouldRestoreAfterOpen: (() -> Bool)?
    var onError: ((String) -> Void)?
    private var panel: PreviewPanel?
    private let sharing = FileSharing()

    func bringForward() -> Bool {
        guard let panel else { return false }
        panel.makeKeyAndOrderFront(nil)
        return true
    }

    func present(_ items: [DesktopItem], startingAt index: Int = 0, onExport: @escaping (URL) -> Bool) {
        guard items.indices.contains(index), !bringForward() else { return }
        let panel = PreviewPanel(items: items, sharing: sharing, onExport: onExport)
        panel.delegate = self
        panel.onError = onError
        sharing.onError = onError
        self.panel = panel
        willPresent?()
        NSApp.activate(ignoringOtherApps: true)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        panel.showItem(at: index)
    }

    // Recheck the entry for each action. A URL can now point to an unrelated replacement.
    private nonisolated static func localEntry(_ item: DesktopItem) -> stat? {
        var info = stat()
        guard item.url.isFileURL, lstat(item.url.path, &info) == 0,
              FileIdentity(info) == item.fileIdentity, info.st_flags & UInt32(SF_DATALESS) == 0,
              info.st_mode & S_IFMT == S_IFREG || info.st_mode & S_IFMT == S_IFDIR,
              FileManager.default.isReadableFile(atPath: item.url.path) else { return nil }
        return info
    }

    static func previewURL(for item: DesktopItem) -> URL? {
        localEntry(item) == nil ? nil : item.url
    }

    @concurrent
    static func summary(for item: DesktopItem) async -> String {
        guard !Task.isCancelled, let info = localEntry(item), info.st_mode & S_IFMT == S_IFREG else { return "" }
        let size = ByteCountFormatter.string(fromByteCount: info.st_size, countStyle: .file)
        guard UTType(filenameExtension: item.url.pathExtension)?.conforms(to: .image) == true,
              let source = CGImageSourceCreateWithURL(item.url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return size }
        let rotated = (5...8).contains(properties[kCGImagePropertyOrientation] as? Int ?? 1)
        return "\(size) · \(rotated ? height : width) × \(rotated ? width : height) px"
    }

    func windowWillClose(_ notification: Notification) {
        guard let panel, notification.object as? NSWindow === panel else { return }
        panel.summaryTask?.cancel()
        self.panel = nil
        guard !panel.opened || shouldRestoreAfterOpen?() == true else { return }
        DispatchQueue.main.async { [weak self] in self?.didDismiss?() }
    }
}

private final class PreviewPanel: NSPanel {
    private let items: [DesktopItem]
    private let sharing: FileSharing
    private let onExport: (URL) -> Bool
    private var index = 0
    private let previous = NSButton()
    private let next = NSButton()
    private(set) var opened = false
    var summaryTask: Task<Void, Never>?
    var onError: ((String) -> Void)?

    init(items: [DesktopItem], sharing: FileSharing, onExport: @escaping (URL) -> Bool) {
        self.items = items
        self.sharing = sharing
        self.onExport = onExport
        let frame = NSRect(x: 0, y: 0, width: 720, height: 520)
        super.init(contentRect: frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        setAccessibilityIdentifier("desktop.preview.panel")
        contentView = QLPreviewView(frame: frame, style: .normal)
        contentMinSize = NSSize(width: 320, height: 240)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false

        let actions = NSStackView()
        func add(_ button: NSButton, _ symbol: String, _ label: String, _ id: String, _ action: Selector) {
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            button.imagePosition = .imageOnly
            button.toolTip = label
            button.setAccessibilityLabel(label)
            button.setAccessibilityIdentifier("desktop.preview." + id)
            button.target = self
            button.action = action
            actions.addArrangedSubview(button)
        }
        if items.count > 1 {
            add(previous, "chevron.left", String(localized: "Previous Item"), "previous", #selector(step))
            add(next, "chevron.right", String(localized: "Next Item"), "next", #selector(step))
        }
        add(NSButton(), "arrow.up.forward.app", String(localized: "Open in Default App"), "open", #selector(openCurrent))
        let shareButton = NSButton()
        shareButton.sendAction(on: .leftMouseDown)
        add(shareButton, "square.and.arrow.up", String(localized: "Share…"), "share", #selector(shareCurrent))
        let controls = NSTitlebarAccessoryViewController()
        controls.layoutAttribute = .right
        controls.view = actions
        actions.setFrameSize(actions.fittingSize)
        addTitlebarAccessoryViewController(controls)
    }

    @objc private func step(_ sender: NSButton) {
        showItem(at: index + (sender === next ? 1 : -1))
    }

    private func validatedURL(at position: Int, exporting: Bool = false) -> URL? {
        let item = items[position]
        guard let url = FilePreview.previewURL(for: item), !exporting || onExport(url) else {
            onError?(item.isDownloadPending ? String(localized: "Download this item before previewing it.")
                : DesktopAccess.AccessError.changedItem.localizedDescription)
            close()
            return nil
        }
        return url
    }

    @objc private func shareCurrent(_ sender: NSButton) {
        guard let url = validatedURL(at: index, exporting: true) else { return }
        sharing.present([url], from: sender)
    }

    @objc private func openCurrent(_ sender: NSButton) {
        sender.isEnabled = false
        Task { [weak self, index] in
            defer { sender.isEnabled = true }
            guard let self, self.isVisible, self.index == index,
                  let url = self.validatedURL(at: index, exporting: true) else { return }
            do {
                try await DesktopAccess.openWithWorkspace(url)
                guard self.isVisible, self.index == index else { return }
                self.opened = true
            } catch {
                guard self.isVisible, self.index == index else { return }
                self.onError?(String(localized: "Could not open “\(self.items[index].name)”.\n\(error.localizedDescription)"))
            }
            self.close()
        }
    }

    func showItem(at position: Int) {
        guard items.indices.contains(position), let url = validatedURL(at: position) else { return }
        let item = items[position]
        index = position
        title = item.name
        subtitle = ""
        summaryTask?.cancel()
        summaryTask = Task { [weak self] in
            let summary = await FilePreview.summary(for: item)
            if !Task.isCancelled { self?.subtitle = summary }
        }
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
