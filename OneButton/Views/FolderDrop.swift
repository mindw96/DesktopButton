import AppKit
import SwiftUI

struct LocalFileDrag {
    let source: FolderLocation
    let items: [DesktopItem]
}

struct PendingTransfer {
    let drag: LocalFileDrag
    let destination: FolderLocation
}

// Markers describe visible destinations without taking mouse events from rows or the marquee.
struct DropSite: NSViewRepresentable {
    let location: FolderLocation
    var isPane = false

    func makeNSView(context: Context) -> Marker { Marker() }
    func updateNSView(_ view: Marker, context: Context) {
        view.target = context.environment.isEnabled ? self : nil
    }

    final class Marker: NSView {
        var target: DropSite?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            var parent = superview
            while let view = parent {
                if let receiver = view as? FolderDropView {
                    receiver.sites.add(self)
                    return
                }
                parent = view.superview
            }
        }
    }
}

@MainActor
final class FolderDropView: NSView {
    fileprivate let sites = NSHashTable<DropSite.Marker>.weakObjects()
    private let store: DesktopStore
    private let session: MenuSession
    private weak var button: NSStatusBarButton?
    private var hover: FolderLocation?
    private var spring: Task<Void, Never>?
    private let outline = CALayer()
    private let onStatusHover: (() -> Void)?

    init(store: DesktopStore, session: MenuSession, button: NSStatusBarButton? = nil,
         onStatusHover: (() -> Void)? = nil) {
        self.store = store
        self.session = session
        self.button = button
        self.onStatusHover = onStatusHover
        super.init(frame: button?.bounds ?? .zero)
        autoresizingMask = [.width, .height]
        wantsLayer = true
        outline.cornerRadius = 6
        outline.borderWidth = 2
        outline.zPosition = 10
        outline.isHidden = true
        layer?.addSublayer(outline)
        setAccessibilityElement(false)
        registerForDraggedTypes([.fileURL, .png, .tiff, .init("public.jpeg")] + NSFilePromiseReceiver.readableDraggedTypes.map { .init($0) })
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        if let button { button.performClick(nil) } else { super.mouseDown(with: event) }
    }

    private func destination(_ info: NSDraggingInfo) -> (FolderLocation, NSRect)? {
        guard store.hasConnection, store.canUseItems, !store.isLoading, session.transfer == nil,
              info.draggingSourceOperationMask.contains(.copy) else { return nil }
        if button != nil { return (store.location, bounds) }
        guard store.folderURL != nil else { return nil }
        var pane: (FolderLocation, NSRect)?
        for view in sites.allObjects where view.window === window && !view.isHiddenOrHasHiddenAncestor {
            guard let site = view.target else { continue }
            let frame = convert(view.visibleRect, from: view)
            guard frame.contains(convert(info.draggingLocation, from: nil)) else { continue }
            if !site.isPane { return (site.location, frame) }
            pane = (site.location, frame)
        }
        return pane
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let (place, rect) = destination(sender) else { reset(); return [] }
        if let source = sender.draggingSource as? FilePointerSurface.PointerView {
            guard let local = source.localDrag, local.source != place,
                  !local.items.contains(where: { file in place.path.contains { $0.identity == file.fileIdentity } })
            else { reset(); return [] }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outline.borderColor = NSColor.controlAccentColor.cgColor
        outline.frame = rect
        outline.isHidden = false
        CATransaction.commit()
        if place != hover {
            spring?.cancel()
            hover = place
            spring = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(850)) } catch { return }
                guard let self, self.hover == place else { return }
                // A drag update while the new folder loads must not cancel the navigation itself.
                self.spring = nil
                if let onStatusHover { onStatusHover() }
                else if place != store.location, await store.navigate(
                    place.favoriteID == store.location.favoriteID ? .branch(place) : .recent(place)
                ) {
                    session.resetSearch()
                }
            }
        }
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { reset() }
    override func draggingEnded(_ sender: NSDraggingInfo) { reset() }

    private func reset() {
        outline.isHidden = true
        spring?.cancel()
        hover = nil
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { reset() }
        guard let (place, _) = destination(sender), hover == place else { return false }
        if let source = sender.draggingSource as? FilePointerSurface.PointerView {
            guard let drag = source.localDrag, drag.source != place else { return false }
            session.transfer = PendingTransfer(drag: drag, destination: place)
            return true
        }
        let board = sender.draggingPasteboard
        do {
            // Resolve file promises in an isolated directory, never in a user folder.
            if board.types?.contains(.fileURL) != true,
               let receivers = board.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],
               !receivers.isEmpty {
                Task { await receive(receivers, at: place) }
            } else {
                let contents = try ClipboardFiles.read(board)
                let id = store.rootIdentity(for: place)
                Task { await save(contents, at: place, rootID: id) }
            }
            return true
        } catch {
            store.reportError(error.localizedDescription, persist: true)
            return false
        }
    }

    private func save(_ contents: ClipboardFiles, at place: FolderLocation, rootID: String?) async {
        if store.folderURL == nil && !store.isLoading { await store.refresh() }
        await store.finishProjection()
        guard store.canUseItems, !store.isLoading, store.folderURL != nil,
              let rootID, rootID == store.rootIdentity(for: place) else {
            store.reportError(String(localized: "Folder Unavailable"), persist: true)
            return
        }
        await store.performFileOperation(.importItems(contents), to: place)
    }

    private func receive(_ receivers: [NSFilePromiseReceiver], at place: FolderLocation) async {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        do {
            let id = store.rootIdentity(for: place)
            try fm.createDirectory(at: root, withIntermediateDirectories: false)
            var urls = [URL]()
            for receiver in receivers {
                let incoming = AsyncThrowingStream<URL, Error> { stream in
                    receiver.receivePromisedFiles(atDestination: root, options: [:], operationQueue: .main) { file, error in
                        if let error { stream.finish(throwing: error) }
                        else { stream.yield(file) }
                    }
                }
                // AppKit publishes the actual names only after the request, including legacy multi-file promises.
                let count = max(1, receiver.fileNames.count)
                for try await url in incoming.prefix(count) {
                    guard url.isFileURL,
                          url.deletingLastPathComponent().resolvingSymlinksInPath().path == root.resolvingSymlinksInPath().path
                    else { throw ClipboardFiles.Problem.unsupported }
                    urls.append(url)
                }
            }
            guard Set(urls).count == urls.count else {
                throw DesktopAccess.AccessError.changedFolder
            }
            await save(.files(urls), at: place, rootID: id)
        } catch { store.reportError(error.localizedDescription, persist: true) }
    }
}
