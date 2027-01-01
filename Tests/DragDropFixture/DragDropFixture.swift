import AppKit
import CryptoKit

private struct ReceivedFile: Codable {
    let name: String
    let sha256: String
    let byteCount: Int
}

private struct DropResult: Codable {
    var preflightDenied: Bool
    var drops: [ReceivedFile] = []
    var sourceMasks: [UInt] = []
    var copySent: Bool?
    var error: String?
}

private final class DropView: NSView, NSDraggingSource, NSFilePromiseProviderDelegate {
    var result: DropResult
    let status = NSTextField(wrappingLabelWithString: "")
    var sample: URL?
    private var sentURL = false
    private var sentPromise = false

    init(probe: URL) {
        result = DropResult(preflightDenied: (try? Data(contentsOf: probe)) == nil)
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
        wantsLayer = true
        layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        layer?.borderColor = NSColor.systemBlue.cgColor
        layer?.borderWidth = 2
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Drop test files here")
        setAccessibilityIdentifier("fixture.dropzone")
        status.isSelectable = true
        status.setAccessibilityIdentifier("fixture.drop.result")
        publish()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func mouseDown(with event: NSEvent) {}

    override func mouseDragged(with event: NSEvent) {
        guard let sample else { return }
        let item: NSDraggingItem
        if sentURL && !sentPromise {
            result.copySent = false
            publish()
            item = NSDraggingItem(pasteboardWriter: NSFilePromiseProvider(fileType: "public.plain-text", delegate: self))
        } else {
            item = NSDraggingItem(pasteboardWriter: sample as NSURL)
        }
        let point = convert(event.locationInWindow, from: nil)
        item.setDraggingFrame(NSRect(x: point.x - 16, y: point.y - 16, width: 32, height: 32),
                              contents: NSWorkspace.shared.icon(forFile: sample.path))
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt point: NSPoint, operation: NSDragOperation) {
        guard let sample else { return }
        if sentURL { sentPromise = true }
        sentURL = true
        result.copySent = operation == .copy && (try? String(contentsOf: sample, encoding: .utf8)) == "Incoming sample"
        publish()
    }

    func filePromiseProvider(_ provider: NSFilePromiseProvider, fileNameForType type: String) -> String {
        "promised.txt"
    }

    func filePromiseProvider(_ provider: NSFilePromiseProvider, writePromiseTo url: URL,
                             completionHandler: @escaping (Error?) -> Void) {
        do {
            try Data("Promised sample".utf8).write(to: url, options: .withoutOverwriting)
            completionHandler(nil)
        } catch { completionHandler(error) }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.draggingSourceOperationMask.contains(.copy) ? .copy : []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggingEntered(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        result.sourceMasks.append(sender.draggingSourceOperationMask.rawValue)
        guard let urls = sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]
        ) as? [URL], !urls.isEmpty, urls.count == sender.draggingPasteboard.pasteboardItems?.count else {
            result.error = "Expected a readable file URL in every dragged pasteboard item"
            publish()
            return false
        }
        do {
            let received = try urls.map { url in
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                return ReceivedFile(name: url.lastPathComponent,
                                    sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
                                    byteCount: data.count)
            }
            result.drops.append(contentsOf: received)
            result.error = nil
            publish()
            return true
        } catch {
            result.error = "Receiver could not read the dropped file: \((error as NSError).code)"
            publish()
            return false
        }
    }

    private func publish() {
        if let data = try? JSONEncoder().encode(result), let text = String(data: data, encoding: .utf8) {
            status.stringValue = text
        }
    }
}

private final class DragDropDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    private var temporaryDirectory: URL?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard CommandLine.arguments.count == 3, ["--probe", "--send"].contains(CommandLine.arguments[1]) else {
            NSApp.terminate(nil)
            return
        }
        let drop = DropView(probe: URL(fileURLWithPath: CommandLine.arguments[2]))
        let title = NSTextField(labelWithString: "Sandbox file drop receiver")
        title.font = .systemFont(ofSize: 24, weight: .semibold)
        let explanation = NSTextField(wrappingLabelWithString: "Drop the temporary test file here. The app has no pre-granted access to the source folder.")
        if CommandLine.arguments[1] == "--send" {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
                temporaryDirectory = directory
                let file = directory.appendingPathComponent("incoming.txt")
                try Data("Incoming sample".utf8).write(to: file)
                drop.sample = file
                drop.setAccessibilityLabel("Drag incoming.txt")
                title.stringValue = "Sandbox file sender"
                explanation.stringValue = "Drag the generated file from the blue area."
            } catch {
                NSApp.terminate(nil)
                return
            }
        }
        let stack = NSStackView(views: [title, explanation, drop, drop.status])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
        drop.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            drop.widthAnchor.constraint(equalToConstant: 520),
            drop.heightAnchor.constraint(equalToConstant: 250),
            drop.status.widthAnchor.constraint(equalToConstant: 520)
        ])
        let window = NSWindow(contentRect: NSRect(x: 60, y: 180, width: 568, height: 510),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "Folder In Bar drag receiver"
        // Keep the test-only target visible when the menu bar app becomes active.
        window.level = .floating
        window.contentView = stack
        window.setAccessibilityIdentifier("fixture.drop.window")
        if let screen = NSScreen.screens.first {
            window.setFrameTopLeftPoint(NSPoint(x: screen.visibleFrame.minX + 40, y: screen.visibleFrame.maxY - 100))
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        if let temporaryDirectory { try? FileManager.default.removeItem(at: temporaryDirectory) }
    }
}

@main
private enum DragDropFixture {
    static func main() {
        let app = NSApplication.shared
        let delegate = DragDropDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
        withExtendedLifetime(delegate) {}
    }
}
