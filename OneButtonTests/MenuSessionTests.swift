import AppKit
import PhotosUI
import SwiftUI
import XCTest
@testable import OneButton

@MainActor
final class MenuSessionTests: XCTestCase {
    func testCompactPanelKeepsShareInsideBoundsAcrossSystemAppearances() async throws {
        try await checkCompactPanel(sidebar: false)
        try await checkCompactPanel(sidebar: true)
    }

    private func checkCompactPanel(sidebar: Bool) async throws {
        let (store, session, image) = try await fixture()
        try await session.photos.addFixture(image)
        defer { session.photos.clear() }
        session.searchVisible = true
        let suite = "compact-menu-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(sidebar, forKey: "folderSidebarVisible")
        let size = PopoverSize(defaults: defaults)
        size.resize(to: PopoverSize.minimumSize)
        let menu = DesktopMenuView(store: store, session: session,
                                   updateController: UpdateController(isEnabled: false),
                                   loginItemController: LoginItemController(allowsChanges: false),
                                   dockIconController: DockIconController(defaults: defaults, applyPolicy: { _ in true }),
                                   popoverSize: size, defaults: defaults, dismiss: {})
        let host = NSHostingView(rootView: menu)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size.size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        func shareButton(in view: NSView) -> SystemShareButton.ShareButton? {
            if let button = view as? SystemShareButton.ShareButton { return button }
            for child in view.subviews {
                if let button = shareButton(in: child) { return button }
            }
            return nil
        }
        for appearance in [NSAppearance.Name.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua] {
            window.appearance = try XCTUnwrap(NSAppearance(named: appearance))
            host.layoutSubtreeIfNeeded()
            let share = try XCTUnwrap(shareButton(in: host))
            let frame = host.convert(share.bounds, from: share)
            XCTAssertEqual(host.bounds.size, PopoverSize.minimumSize)
            XCTAssertFalse(frame.isEmpty)
            XCTAssertTrue(host.bounds.contains(frame), "\(appearance) clips Share: \(frame)")
            XCTAssertTrue(share.isEnabled)
            XCTAssertEqual(share.toolTip, String(localized: "Share 1 Attachment…"))
        }
    }

    func testPickerRequestsOnlyOrderedImagesWithCurrentEncoding() {
        for category: PhotoCategory in [.images, .screenshots, .landscape, .portrait] {
            let config = category.configuration
            XCTAssertNotNil(config.filter)
            XCTAssertEqual(config.selectionLimit, 0)
            XCTAssertEqual(config.preferredAssetRepresentationMode, .current)
            XCTAssertEqual(config.selection, .ordered)
            #if !LEGACY_PHOTOS_SDK
            if #available(macOS 27.3, *) {
                XCTAssertEqual(config.minimumSelectionLimit, 1)
                XCTAssertEqual(config.searchText?.prefersAutomaticFocus, true)
            }
            #endif
        }
    }

    func testReopeningAndEditingSearchInOneTurnLoadsLatestFilesOnce() async throws {
        var loads = 0
        let (store, session, _) = try await fixture { loads += 1 }
        let folder = try XCTUnwrap(store.folderURL)
        let newFile = folder.appendingPathComponent("new.pdf")
        try Data([1]).write(to: newFile)
        let latest = FolderFilter(query: "new", kind: .pdf)

        session.apply(FolderFilter(), refresh: true)
        session.apply(FolderFilter(query: "n"))
        session.apply(latest)
        try await waitForFilter(latest, in: store)

        XCTAssertEqual(loads, 2) // Initial fixture load and one reload.
        XCTAssertEqual(store.items.map(\.url), [newFile])
        try Data([2]).write(to: folder.appendingPathComponent("later.txt"))
        session.apply(FolderFilter())
        try await waitForFilter(FolderFilter(), in: store)
        XCTAssertEqual(loads, 2)
        XCTAssertEqual(store.totalItemCount, 2)
    }

    func testReturningFromSearchKeepsPhotosAloneUntilAFileIsSelected() async throws {
        let (store, session, image) = try await fixture()
        let selection = DesktopSelection()
        let file = try XCTUnwrap(store.items.first)
        XCTAssertEqual(selection.returnFallback(in: store.items, hasPhotos: false), file.selectionKey)
        try await session.photos.addFixture(image)
        let copy = try XCTUnwrap(session.photos.validatedURLs()?.first)
        let filter = FolderFilter(query: "notes")
        session.apply(filter)
        try await waitForFilter(filter, in: store)
        XCTAssertNil(selection.returnFallback(in: store.items, hasPhotos: !session.photos.entries.isEmpty))
        XCTAssertTrue(selection.ids.isEmpty)
        let urls = session.exportURLs(files: store.items.filter(selection.contains),
                                      expectedCount: selection.ids.count, includePhotos: true)
        XCTAssertEqual(urls, [copy])
        session.photos.clear()
    }

    func testSearchScrollTargetPreservesTheLeadAndRejectsAReplacementAtTheSamePath() async throws {
        let (store, _, _) = try await fixture()
        let folder = try XCTUnwrap(store.folderURL)
        for name in ["a.txt", "b.txt"] {
            try Data([1]).write(to: folder.appendingPathComponent(name))
        }
        await store.refresh()
        let files = store.items
        let second = try XCTUnwrap(files.first { $0.url.lastPathComponent == "b.txt" })
        let last = try XCTUnwrap(files.first { $0.url.lastPathComponent == "notes.txt" })
        var selection = DesktopSelection()
        selection.select(second, modifiers: [], in: files)
        selection.select(last, modifiers: .command, in: files)
        XCTAssertEqual(selection.visibleLead(in: files), last.selectionKey)
        XCTAssertNil(selection.returnFallback(in: files, hasPhotos: false))
        XCTAssertEqual(selection.visibleLead(in: [second]), second.selectionKey)
        try Data([2]).write(to: last.url, options: .atomic)
        await store.refresh()
        XCTAssertEqual(selection.visibleLead(in: store.items), second.selectionKey)
        XCTAssertNil(selection.visibleLead(in: store.items.filter { $0.url == last.url }))
    }

    func testStagingExcludesIncidentalSelectionAndDoesNotLeasePreviewPhotos() async throws {
        let (store, session, image) = try await fixture()
        let file = try XCTUnwrap(store.items.first)
        session.shelf.add([file])
        try await session.photos.addFixture(image)
        let copy = try XCTUnwrap(session.photos.validatedURLs()?.first)
        let other = file.url.deletingLastPathComponent().appendingPathComponent("unrelated.txt")
        try Data("private".utf8).write(to: other)
        await store.refresh()
        let browsing = [try XCTUnwrap(store.items.first { $0.url == other })]
        XCTAssertEqual(session.attachmentFiles(selection: browsing), [file])
        XCTAssertEqual(session.exportURLs(files: browsing, expectedCount: 1, includePhotos: true, forPreview: true),
                       [file.url, copy])
        XCTAssertEqual(store.dragURLs(for: browsing), [other])
        XCTAssertEqual(session.photos.entries.first?.previewItem?.url, copy)
        try Data("unrelated".utf8).write(to: file.url, options: .atomic)
        XCTAssertTrue(session.exportURLs(files: browsing, expectedCount: 1, includePhotos: true).isEmpty)
        XCTAssertEqual(session.shelf.invalid.count, 1)
        session.photos.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
    }

    func testTotalsCountOnlyKnownRegularFilesAndUseTheOriginalIdentity() async throws {
        let (store, _, _) = try await fixture()
        let file = try XCTUnwrap(store.items.first)
        let directory = file.url.deletingLastPathComponent()
        let folder = DesktopItem(url: directory, name: "folder", isDirectory: true, fileIdentity: FileIdentity(directory))
        let total = try await FileTotal.measure([file, folder])
        XCTAssertEqual(total, FileTotal(bytes: 6, unavailable: 1))
        try Data("different".utf8).write(to: file.url, options: .atomic)
        let replaced = try await FileTotal.measure([file])
        XCTAssertEqual(replaced, FileTotal(bytes: 0, unavailable: 1))
        XCTAssertEqual(replaced.label(count: 1), "—")
        var info = file
        info.size = 6
        info.tags = ["A", "B"]
        XCTAssertNil(info.detail(for: .name))
        XCTAssertEqual(info.detail(for: .tags), "A, B")
        XCTAssertEqual(info.detail(for: .size), ByteCountFormatter.string(fromByteCount: 6, countStyle: .file))
    }

    func testMixedExportUsesValidatedFilesThenPhotosAndKeepsDelayedCopies() async throws {
        let (store, session, image) = try await fixture()
        let files = store.items
        try await session.photos.addFixture(image)
        let copy = try XCTUnwrap(session.photos.validatedURLs()?.first)
        XCTAssertEqual(session.exportURLs(files: files, expectedCount: 1, includePhotos: true),
                       [files[0].url, copy])
        XCTAssertEqual(session.exportURLs(files: [], expectedCount: 0, includePhotos: true), [copy])
        XCTAssertEqual(session.exportURLs(files: files, expectedCount: 1, includePhotos: false), [files[0].url])
        session.photos.clear()
        XCTAssertEqual(try Data(contentsOf: copy), try Data(contentsOf: image))
        XCTAssertTrue(FileManager.default.fileExists(atPath: files[0].url.path))
    }

    func testStaleHiddenOrReplacedFilePreventsPartialPhotoExport() async throws {
        let (store, session, image) = try await fixture()
        let files = store.items
        try await session.photos.addFixture(image)
        let copy = try XCTUnwrap(session.photos.validatedURLs()?.first)
        XCTAssertTrue(session.exportURLs(files: [], expectedCount: 1, includePhotos: true).isEmpty)
        session.prepareShortcut(FolderFilter(kind: .images))
        XCTAssertTrue(session.exportURLs(files: files, expectedCount: 1, includePhotos: true).isEmpty)
        await store.refresh(applying: session.filter)
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertTrue(session.exportURLs(files: files, expectedCount: 1, includePhotos: true).isEmpty)
        session.prepareShortcut(FolderFilter())
        await store.refresh(applying: session.filter)
        try Data("replacement".utf8).write(to: files[0].url, options: .atomic)
        XCTAssertTrue(session.exportURLs(files: files, expectedCount: 1, includePhotos: true).isEmpty)
        session.photos.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
    }

    func testInvalidPhotoNeverExportsOnlyFolderFiles() async throws {
        let (store, session, image) = try await fixture()
        try await session.photos.addFixture(image)
        let copy = try XCTUnwrap(session.photos.validatedURLs()?.first)
        try FileManager.default.removeItem(at: copy)
        XCTAssertTrue(session.exportURLs(files: store.items, expectedCount: 1, includePhotos: true).isEmpty)
        XCTAssertNotNil(store.errorMessage)
        XCTAssertTrue(session.photos.entries[0].failed)
        XCTAssertTrue(FileManager.default.fileExists(atPath: image.path))
    }

    private func waitForFilter(_ filter: FolderFilter, in store: DesktopStore) async throws {
        for _ in 0..<100 {
            if store.filter == filter && !store.isLoading { return }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTFail("Timed out waiting for the filter to apply")
    }

    private func fixture(onLoad: @escaping () -> Void = {}) async throws -> (DesktopStore, MenuSession, URL) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = root.appendingPathComponent("folder", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        let image = root.appendingPathComponent("same.png")
        try Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=")!.write(to: image)
        try Data("sample".utf8).write(to: folder.appendingPathComponent("notes.txt"))
        let suite = "menu-session-tests-" + UUID().uuidString
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let store = DesktopStore(defaults: UserDefaults(suiteName: suite)!) { _ in
            onLoad()
            return (folder, try DesktopItem.contents(of: folder))
        }
        await store.refresh()
        let session = MenuSession(store: store, photos: PhotoAttachments(directory: root.appendingPathComponent("cache")))
        return (store, session, image)
    }
}
