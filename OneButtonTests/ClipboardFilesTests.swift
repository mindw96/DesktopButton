import AppKit
import XCTest
@testable import OneButton

@MainActor
private final class MenuBarDrag: NSObject, NSDraggingInfo {
    let draggingPasteboard = NSPasteboard.withUniqueName()
    var draggingSourceOperationMask: NSDragOperation = .copy
    var draggingDestinationWindow: NSWindow? { nil }
    var draggingSource: Any? { nil }
    var draggingLocation: NSPoint { .zero }
    var draggedImageLocation: NSPoint { .zero }
    nonisolated var draggedImage: NSImage? { nil }
    var draggingSequenceNumber: Int { 1 }
    var draggingFormation: NSDraggingFormation = .default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func resetSpringLoading() {}
    func slideDraggedImage(to screenPoint: NSPoint) {}
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions = [], for view: NSView?,
                                classes: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
                                using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
}

@MainActor
final class ClipboardFilesTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    private var folder: URL { root.appendingPathComponent("Folder", isDirectory: true) }
    private let suite = "ClipboardFiles.\(UUID())"
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private lazy var board = NSPasteboard.withUniqueName()
    private let fm = FileManager.default
    private let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=")!

    private func fixture() async throws -> DesktopStore {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let bookmark = try folder.bookmarkData(options: [.withSecurityScope])
        defaults.set(bookmark, forKey: "desktopBookmark")
        defaults.set(bookmark, forKey: "desktopWritableBookmark")
        let store = DesktopStore(defaults: defaults)
        await store.refresh()
        XCTAssertNil(store.errorMessage)
        return store
    }

    private func cleanUp() {
        board.releaseGlobally()
        defaults.removePersistentDomain(forName: suite)
        try? fm.removeItem(at: root)
    }

    func testStatusButtonAcceptsOnlyCopyAndImportsBeforeFirstOpen() async throws {
        defer { cleanUp() }
        _ = try await fixture()
        let store = DesktopStore(defaults: defaults)
        XCTAssertNil(store.folderURL)
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let drag = MenuBarDrag()
        defer {
            NSStatusBar.system.removeStatusItem(status)
            drag.draggingPasteboard.releaseGlobally()
        }
        let button = try XCTUnwrap(status.button)
        let view = FolderDropView(store: store, session: MenuSession(store: store), button: button)
        button.addSubview(view)
        let source = root.appendingPathComponent("photo.png")
        try png.write(to: source)
        XCTAssertTrue(drag.draggingPasteboard.writeObjects([source as NSURL]))
        drag.draggingSourceOperationMask = .move
        XCTAssertEqual(view.draggingEntered(drag), [])
        XCTAssertFalse(view.performDragOperation(drag))
        drag.draggingSourceOperationMask = .copy
        XCTAssertEqual(view.draggingEntered(drag), .copy)
        XCTAssertTrue(view.performDragOperation(drag))
        let deadline = Date().addingTimeInterval(5)
        while store.items.isEmpty && store.errorMessage == nil && Date() < deadline { await Task.yield() }
        XCTAssertNil(store.errorMessage)
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("photo.png")), png)
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testPasteMultipleFilesPreservesOriginalsAndAvoidsOccupiedNames() async throws {
        defer { cleanUp() }
        let store = try await fixture()
        let source = root.appendingPathComponent("paper.pdf")
        let existing = folder.appendingPathComponent("paper.pdf")
        let link = folder.appendingPathComponent("paper 2.pdf")
        let other = folder.appendingPathComponent("notes")
        try Data([1]).write(to: source)
        try Data([2]).write(to: existing)
        try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "missing")
        try Data([3]).write(to: other)
        XCTAssertTrue(FileCommand.copy([source, other], pathsOnly: false, to: board))
        await store.pasteFiles(from: board)
        XCTAssertNil(store.errorMessage)
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("paper 3.pdf")), Data([1]))
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("notes 2")), Data([3]))
        XCTAssertEqual(try Data(contentsOf: source), Data([1]))
        XCTAssertEqual(try Data(contentsOf: existing), Data([2]))
        XCTAssertEqual(try Data(contentsOf: other), Data([3]))
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: link.path), "missing")
        XCTAssertEqual(store.items.count, 5)
    }

    func testRejectsUnsupportedSourcesWithoutLeavingPartialCopies() async throws {
        defer { cleanUp() }
        let store = try await fixture()
        let file = root.appendingPathComponent("ok")
        let link = root.appendingPathComponent("link")
        let package = root.appendingPathComponent("Example.app", isDirectory: true)
        try fm.createDirectory(at: package, withIntermediateDirectories: false)
        try Data([8]).write(to: file)
        try fm.createSymbolicLink(at: link, withDestinationURL: file)
        for bad in [link, package, folder, root.appendingPathComponent("gone")] {
            XCTAssertTrue(FileCommand.copy([file, bad], pathsOnly: false, to: board))
            await store.pasteFiles(from: board)
            XCTAssertNotNil(store.errorMessage)
            XCTAssertTrue(try fm.contentsOfDirectory(atPath: folder.path).isEmpty)
        }
        XCTAssertEqual(try Data(contentsOf: file), Data([8]))
    }

    func testReadOnlyBookmarkAndReplacedFolderPreventWrites() async throws {
        defer { cleanUp() }
        let store = try await fixture()
        let source = root.appendingPathComponent("test.txt")
        try Data([9]).write(to: source)
        XCTAssertTrue(FileCommand.copy([source], pathsOnly: false, to: board))
        let writable = try XCTUnwrap(defaults.data(forKey: "desktopWritableBookmark"))
        defaults.removeObject(forKey: "desktopWritableBookmark")
        await store.pasteFiles(from: board)
        XCTAssertEqual(store.errorMessage, ClipboardFiles.Problem.readOnly.localizedDescription)
        defaults.set(writable, forKey: "desktopWritableBookmark")
        let original = root.appendingPathComponent("Original", isDirectory: true)
        try fm.moveItem(at: folder, to: original)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        await store.pasteFiles(from: board)
        XCTAssertEqual(store.errorMessage, DesktopAccess.AccessError.changedFolder.localizedDescription)
        for url in [folder, original] { XCTAssertTrue(try fm.contentsOfDirectory(atPath: url.path).isEmpty) }
    }

    func testReplacedDestinationDuringCopyCleansOnlyOwnedTemporaryFiles() async throws {
        defer { cleanUp() }
        _ = try await fixture()
        let file = root.appendingPathComponent("in.txt")
        try Data([1]).write(to: file)
        let target = folder
        let old = root.appendingPathComponent("old", isDirectory: true)
        do {
            try await ClipboardFiles.files([file]).save(in: target) {
                let manager = FileManager.default
                guard let temporary = try manager.contentsOfDirectory(atPath: target.path).first else { return }
                try manager.moveItem(at: target, to: old)
                try manager.createDirectory(at: target, withIntermediateDirectories: false)
                try Data([2]).write(to: target.appendingPathComponent(temporary))
            }
            XCTFail("Accepted a replaced destination")
        } catch DesktopAccess.AccessError.changedFolder {}
        let survivor = try XCTUnwrap(fm.contentsOfDirectory(at: target, includingPropertiesForKeys: nil).first)
        XCTAssertEqual(try Data(contentsOf: survivor), Data([2]))
        XCTAssertTrue(try fm.contentsOfDirectory(atPath: old.path).isEmpty)
    }

    func testImageCopyPublishesPixelsAndPasteWritesPNG() async throws {
        defer { cleanUp() }
        let store = try await fixture()
        let source = folder.appendingPathComponent("image.png")
        try png.write(to: source)
        await store.refresh()
        let item = try XCTUnwrap(store.items.first)
        await store.copyImage(item, to: board)
        XCTAssertNil(store.errorMessage)
        XCTAssertNil(board.data(forType: .fileURL))
        let data = try XCTUnwrap(board.data(forType: .png))
        XCTAssertEqual(NSBitmapImageRep(data: data)?.pixelsWide, 1)
        await store.pasteFiles(from: board)
        XCTAssertNil(store.errorMessage)
        let file = try XCTUnwrap(store.items.first { $0.fileIdentity != item.fileIdentity })
        XCTAssertEqual(file.url.pathExtension, "png")
        XCTAssertEqual(NSBitmapImageRep(data: try Data(contentsOf: file.url))?.pixelsHigh, 1)
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testTIFFPasteCreatesPNGInCurrentSubfolderAndLeavesClipboardIntact() async throws {
        defer { cleanUp() }
        let store = try await fixture()
        try fm.createDirectory(at: folder.appendingPathComponent("Nested"), withIntermediateDirectories: false)
        await store.refresh()
        let child = try XCTUnwrap(store.items.first)
        let entered = await store.navigate(.child(child))
        XCTAssertTrue(entered)
        let tiff = try XCTUnwrap(NSBitmapImageRep(data: png)?.tiffRepresentation)
        board.clearContents()
        XCTAssertTrue(board.setData(tiff, forType: .tiff))
        await store.pasteFiles(from: board)
        XCTAssertNil(store.errorMessage)
        let image = try XCTUnwrap(store.items.first)
        XCTAssertTrue(image.isChild(of: child.url))
        XCTAssertEqual(try Data(contentsOf: image.url).prefix(8), png.prefix(8))
        XCTAssertEqual(board.data(forType: .tiff), tiff)
    }

    func testInvalidOrReplacedImageDoesNotReplaceClipboard() async throws {
        defer { cleanUp() }
        let store = try await fixture()
        let source = folder.appendingPathComponent("damaged.png")
        try Data([0]).write(to: source)
        await store.refresh()
        board.clearContents()
        XCTAssertTrue(board.setString("keep", forType: .string))
        let item = try XCTUnwrap(store.items.first)
        await store.copyImage(item, to: board)
        XCTAssertEqual(store.errorMessage, ClipboardFiles.Problem.invalidImage.localizedDescription)
        try png.write(to: source, options: .atomic)
        await store.copyImage(item, to: board)
        XCTAssertNotNil(store.errorMessage)
        XCTAssertEqual(board.string(forType: .string), "keep")
        await store.pasteFiles(from: board)
        XCTAssertEqual(store.errorMessage, ClipboardFiles.Problem.empty.localizedDescription)
        XCTAssertEqual(store.items.count, 1)
    }
}
