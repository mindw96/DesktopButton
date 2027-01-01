import AppKit
import Combine
import PhotosUI

/// Outlives the transient popover, including while Photos owns the key window.
@MainActor
final class MenuSession: ObservableObject {
    let photos: PhotoAttachments
    let shelf: AttachmentShelf
    @Published var isPinned = false
    @Published var transfer: PendingTransfer?
    let picker = PhotoPickerPresenter()
    let preview = FilePreview()
    let shortcut = GlobalShortcut()
    private var applicationPicker: NSOpenPanel?
    let sharing = FileSharing()
    var reopen: (() -> Void)?
    @Published var searchVisible = false
    @Published private(set) var filter = FolderFilter()
    @Published private(set) var navigationRevision = 0
    private var pendingUpdate: Task<Void, Never>?
    private var needsRefresh = false
    private let store: DesktopStore

    init(store: DesktopStore, photos: PhotoAttachments? = nil) {
        self.photos = photos ?? PhotoAttachments()
        self.store = store
        self.shelf = AttachmentShelf(store: store)
        sharing.onError = { [weak store] in store?.reportError($0) }
        preview.onError = { [weak store] in store?.reportError($0, persist: true) }
    }

    func apply(_ value: FolderFilter, refresh: Bool = false) {
        if value != filter { filter = value }
        // A query typed as the popover reopens must keep its pending folder reload.
        needsRefresh = needsRefresh || refresh
        guard pendingUpdate == nil else { return }
        pendingUpdate = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            self.pendingUpdate = nil
            let requested = self.filter
            if self.needsRefresh {
                self.needsRefresh = false
                await self.store.refresh(applying: requested)
            } else {
                await self.store.setFilter(requested)
            }
            // A cancelled date lookup can roll back Today. Never replace an edit made meanwhile.
            if requested.usesDates && self.filter == requested && !self.store.filter.usesDates {
                self.filter = self.store.filter
            }
        }
    }

    func prepareShortcut(_ value: FolderFilter) {
        store.returnToPrimary()
        resetSearch(value)
    }

    func bringPanelForward() -> Bool {
        if let applicationPicker {
            applicationPicker.makeKeyAndOrderFront(nil)
            return true
        }
        return preview.bringForward() || shortcut.bringForward() || picker.bringForward()
    }

    func chooseApplication(for item: DesktopItem) {
        guard !bringPanelForward() else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.title = String(localized: "Open With")
        applicationPicker = panel
        NSApp.activate(ignoringOtherApps: true)
        Task {
            let result = await panel.begin()
            applicationPicker = nil
            guard result == .OK, let app = panel.url else { reopen?(); return }
            defer { app.stopAccessingSecurityScopedResource() }
            if !(await store.open(item, with: app)) { reopen?() }
        }
    }

    func resetSearch(_ value: FolderFilter = FolderFilter()) {
        pendingUpdate?.cancel()
        pendingUpdate = nil
        needsRefresh = false
        filter = value
        searchVisible = value.isActive
        navigationRevision += 1
    }

    func choosePhotos(_ category: PhotoCategory) {
        #if DEBUG
        // UI integration tests only use a generated image from their own sandbox.
        if Bundle.main.bundleIdentifier == "com.onebutton.desktop.dragtest",
           ProcessInfo.processInfo.arguments.contains("--ui-testing"),
           ProcessInfo.processInfo.arguments.contains("--generated-photo") {
            picker.willPresent?()
            Task {
                defer { picker.didDismiss?() }
                do {
                    let image = NSImage(size: NSSize(width: 24, height: 24), flipped: false) { rect in
                        NSColor.systemIndigo.setFill()
                        rect.fill()
                        return true
                    }
                    let file = FileManager.default.temporaryDirectory.appendingPathComponent("Fixture-\(UUID()).png")
                    guard let data = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: data),
                          let png = bitmap.representation(using: .png, properties: [:]) else { return }
                    try png.write(to: file)
                    defer { try? FileManager.default.removeItem(at: file) }
                    try await photos.addFixture(file)
                } catch { store.reportError(error.localizedDescription) }
            }
            return
        }
        #endif
        picker.present(category) { [weak self] items in
            if !items.isEmpty { self?.photos.add(items) }
        }
    }

    // Explicit staging isolates attachments from incidental clicks while browsing.
    func attachmentFiles(selection: @autoclosure () -> [DesktopItem]) -> [DesktopItem] {
        shelf.files.isEmpty ? selection() : shelf.files
    }

    func exportURLs(files: [DesktopItem], expectedCount: Int, includePhotos: Bool,
                    forPreview: Bool = false) -> [URL] {
        let urls: [URL]
        if !shelf.files.isEmpty {
            guard let validated = shelf.validatedURLs() else { return [] }
            urls = validated
        } else {
            guard files.count == expectedCount, !store.isFilteringDates, store.filter == filter else { return [] }
            urls = files.isEmpty ? [] : store.dragURLs(for: files)
            guard urls.count == files.count else { return [] }
        }
        guard includePhotos else { return urls }
        guard let photoURLs = photos.validatedURLs(), !photoURLs.isEmpty else {
            store.reportError(String(localized: "Check the photos before sharing."))
            return []
        }
        if !forPreview { photos.markExported() }
        return urls + photoURLs
    }
}

enum PhotoCategory {
    case images, screenshots, landscape, portrait

    var configuration: PHPickerConfiguration {
        var config = PHPickerConfiguration()
        config.selectionLimit = 0
        config.selection = .ordered
        config.preferredAssetRepresentationMode = .current
        config.filter = self == .screenshots ? .screenshots : .images
        #if !LEGACY_PHOTOS_SDK
        if #available(macOS 27.3, *) {
            config.minimumSelectionLimit = 1
            switch self {
            case .landscape: config.filter = .all(of: [.images, .landscapeAspectRatio])
            case .portrait: config.filter = .all(of: [.images, .portraitAspectRatio])
            default: break
            }
            var search = PHPickerSearchText("")
            search.prefersAutomaticFocus = true
            config.searchText = search
        }
        #endif
        return config
    }
}

@MainActor
final class PhotoPickerPresenter: NSObject, PHPickerViewControllerDelegate, NSWindowDelegate {
    private var panel: NSPanel?
    private var completion: (([PHPickerResult]) -> Void)?
    var willPresent: (() -> Void)?
    var didDismiss: (() -> Void)?

    @discardableResult
    func bringForward() -> Bool {
        guard let panel else { return false }
        panel.makeKeyAndOrderFront(nil)
        return true
    }

    func present(_ category: PhotoCategory, completion: @escaping ([PHPickerResult]) -> Void) {
        guard !bringForward() else { return }
        let picker = PHPickerViewController(configuration: category.configuration)
        picker.delegate = self
        let preferredSize = NSSize(width: 740, height: 560)
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: preferredSize),
                            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        panel.title = String(localized: "Add from Photos")
        panel.setAccessibilityIdentifier("desktop.photos.panel")
        panel.contentViewController = picker
        panel.contentMinSize = NSSize(width: 400, height: 360)
        // Installing PhotosUI's remote view can replace the initial frame with its placeholder size.
        panel.setContentSize(preferredSize)
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        self.panel = panel
        self.completion = completion
        willPresent?()
        NSApp.activate(ignoringOtherApps: true)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        guard panel?.contentViewController === picker else { return }
        finish(results)
    }

    func windowWillClose(_ notification: Notification) {
        guard let panel, notification.object as? NSWindow === panel else { return }
        finish([], closing: true)
    }

    private func finish(_ results: [PHPickerResult], closing: Bool = false) {
        guard let panel else { return }
        self.panel = nil
        panel.delegate = nil
        if !closing { panel.close() }
        let callback = completion
        completion = nil
        callback?(results)
        DispatchQueue.main.async { [weak self] in self?.didDismiss?() }
    }
}
