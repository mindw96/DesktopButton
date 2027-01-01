import XCTest
@testable import OneButton

@MainActor
final class FolderOperationsTests: XCTestCase {
    private let fm = FileManager.default
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    private var home: URL { root.appendingPathComponent("Home", isDirectory: true) }
    private var target: URL { root.appendingPathComponent("Favorite", isDirectory: true) }
    private var text: URL { home.appendingPathComponent("notes.txt") }
    private var folder: URL { home.appendingPathComponent("Folder", isDirectory: true) }
    private let payload = Data(repeating: 0x49, count: 250_000)

    private func fixture(writable: Bool = true) async throws -> DesktopStore {
        let suite = "FolderOperations.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { [root] in
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            try FileManager.default.removeItem(at: root)
        }
        try fm.createDirectory(at: folder.appendingPathComponent("Empty"), withIntermediateDirectories: true)
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        try payload.write(to: text)
        try Data("Hello".utf8).write(to: folder.appendingPathComponent("inside.txt"))
        let bookmark = try home.bookmarkData(options: [.withSecurityScope])
        defaults.set(bookmark, forKey: "desktopBookmark")
        if writable { defaults.set(bookmark, forKey: "desktopWritableBookmark") }
        _ = try DesktopAccess(defaults: defaults).addFavorite(target)
        let store = DesktopStore(defaults: defaults)
        await store.refresh()
        XCTAssertEqual(store.items.count, 2)
        return store
    }

    func testCreateFolderRejectsInvalidAndExistingNames() async throws {
        let store = try await fixture()
        for name in ["", " ", "../wrong", ".secret", "bad/name", "bad\0name", "Folder", "notes.txt"] {
            let keys = await store.performFileOperation(.createFolder(name))
            XCTAssertTrue(keys.isEmpty)
            XCTAssertNotNil(store.errorMessage)
        }
        let keys = await store.performFileOperation(.createFolder("새 폴더"))
        XCTAssertNil(store.errorMessage)
        let item = try XCTUnwrap(store.items.first { $0.url.lastPathComponent == "새 폴더" })
        XCTAssertTrue(item.isDirectory)
        XCTAssertEqual(keys, [try XCTUnwrap(item.selectionKey)])
        XCTAssertEqual(try Data(contentsOf: text), payload)
    }

    func testDuplicateBothFileAndFolderNumbersConflictsWithoutClobbering() async throws {
        let store = try await fixture()
        let link = home.appendingPathComponent("notes 2.txt")
        try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "missing")
        let result = await store.performFileOperation(.duplicate, on: store.items)
        XCTAssertNil(store.errorMessage)
        XCTAssertEqual(Set(result.map { $0.url.lastPathComponent }), ["notes 3.txt", "Folder 2"])
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: link.path), "missing")
        XCTAssertEqual(try Data(contentsOf: home.appendingPathComponent("notes 3.txt")), payload)
        XCTAssertEqual(try Data(contentsOf: home.appendingPathComponent("Folder 2/inside.txt")), Data("Hello".utf8))
        XCTAssertTrue(fm.fileExists(atPath: home.appendingPathComponent("Folder 2/Empty").path))
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: home.path).count, 5)
    }

    func testArchiveIncludesEmptyDirectoriesAndNeverReplacesAnExistingZip() async throws {
        let store = try await fixture()
        let items = store.items
        let first = await store.performFileOperation(.compress, on: items)
        let archive = try XCTUnwrap(first.first?.url)
        XCTAssertEqual(archive.pathExtension, "zip")
        let data = try Data(contentsOf: archive)
        XCTAssertEqual(data.prefix(4), Data([0x50, 0x4b, 0x03, 0x04]))
        XCTAssertEqual(data.suffix(22).prefix(4), Data([0x50, 0x4b, 0x05, 0x06]))
        XCTAssertEqual(data.suffix(12).first, 4)
        XCTAssertLessThan(data.count, payload.count)
        for name in ["Folder/", "Folder/Empty/", "Folder/inside.txt", "notes.txt"] {
            XCTAssertNotNil(data.range(of: Data(name.utf8)))
        }
        let second = await store.performFileOperation(.compress, on: items)
        XCTAssertNotEqual(try XCTUnwrap(second.first?.url), archive)
        XCTAssertEqual(try Data(contentsOf: archive), data)
    }

    func testFolderLinkRejectsWholeCopyAndZipAndCleansTemporaryFiles() async throws {
        let store = try await fixture()
        try fm.createSymbolicLink(at: folder.appendingPathComponent("shortcut"), withDestinationURL: text)
        for operation in [FolderOperation.duplicate, .compress] {
            let result = await store.performFileOperation(operation, on: store.items)
            XCTAssertTrue(result.isEmpty)
            XCTAssertNotNil(store.errorMessage)
            XCTAssertEqual(Set(try fm.contentsOfDirectory(atPath: home.path)), ["Folder", "notes.txt"])
        }
    }

    func testMovePreflightsEveryCollisionAndRejectsReplacedItems() async throws {
        let store = try await fixture()
        let favorite = FolderLocation(favoriteID: try XCTUnwrap(store.favorites.first?.id))
        let moved = target.appendingPathComponent("notes.txt")
        try Data("Keep".utf8).write(to: moved)
        let result = await store.performFileOperation(.move, on: store.items, to: favorite)
        XCTAssertTrue(result.isEmpty)
        XCTAssertEqual(try Data(contentsOf: moved), Data("Keep".utf8))
        XCTAssertTrue(fm.fileExists(atPath: folder.path))
        let item = try XCTUnwrap(store.items.first { !$0.isDirectory })
        try Data("Replacement".utf8).write(to: text, options: .atomic)
        try fm.removeItem(at: moved)
        let rejected = await store.performFileOperation(.move, on: [item], to: favorite)
        XCTAssertTrue(rejected.isEmpty)
        XCTAssertEqual(try Data(contentsOf: text), Data("Replacement".utf8))
        XCTAssertTrue(try fm.contentsOfDirectory(atPath: target.path).isEmpty)
    }

    func testCopyToFavoriteAndMoveFromOriginAfterSwitch() async throws {
        let store = try await fixture()
        let favorite = FolderLocation(favoriteID: try XCTUnwrap(store.favorites.first?.id))
        let source = store.location
        let file = try XCTUnwrap(store.items.first { !$0.isDirectory })
        let child = try XCTUnwrap(store.subfolders.first)
        let copy = await store.performFileOperation(.copy, on: [child], to: favorite)
        XCTAssertEqual(copy.count, 1)
        XCTAssertTrue(fm.fileExists(atPath: folder.path))
        XCTAssertEqual(try Data(contentsOf: target.appendingPathComponent("Folder/inside.txt")), Data("Hello".utf8))
        await store.navigate(.root(favorite.favoriteID))
        let moved = await store.performFileOperation(.move, on: [file], from: source)
        XCTAssertEqual(moved.first?.identity, file.fileIdentity)
        XCTAssertFalse(fm.fileExists(atPath: text.path))
        XCTAssertEqual(try Data(contentsOf: target.appendingPathComponent("notes.txt")), payload)
    }

    func testInvalidSubfolderAndRemovedFavoriteCannotReceiveCopies() async throws {
        let store = try await fixture()
        let child = try XCTUnwrap(store.subfolders.first)
        let inside = FolderLocation(path: [FolderStep(name: "Folder", identity: try XCTUnwrap(child.fileIdentity))])
        let recursive = await store.performFileOperation(.copy, on: [child], to: inside)
        XCTAssertTrue(recursive.isEmpty)
        try fm.moveItem(at: folder, to: home.appendingPathComponent("Original"))
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        let failed = await store.performFileOperation(.importItems(.files([text])), to: inside)
        XCTAssertTrue(failed.isEmpty)
        XCTAssertTrue(try fm.contentsOfDirectory(atPath: folder.path).isEmpty)
        let id = try XCTUnwrap(store.favorites.first?.id)
        await store.removeFavorite(id: id)
        let removed = await store.performFileOperation(.importItems(.files([text])), to: FolderLocation(favoriteID: id))
        XCTAssertTrue(removed.isEmpty)
        XCTAssertTrue(try fm.contentsOfDirectory(atPath: target.path).isEmpty)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: home.path).count, 3)
    }

    func testReadOnlyConnectionCannotWriteOrMoveButCanCopyOut() async throws {
        let store = try await fixture(writable: false)
        let file = try XCTUnwrap(store.items.first { !$0.isDirectory })
        let favorite = FolderLocation(favoriteID: try XCTUnwrap(store.favorites.first?.id))
        for operation in [FolderOperation.createFolder("wrong"), .duplicate, .compress, .move] {
            let destination: FolderLocation?
            if case .move = operation { destination = favorite } else { destination = nil }
            let blocked = await store.performFileOperation(operation, on: [file], to: destination)
            XCTAssertTrue(blocked.isEmpty)
            XCTAssertNotNil(store.errorMessage)
        }
        let copied = await store.performFileOperation(.copy, on: [file], to: favorite)
        XCTAssertEqual(copied.count, 1)
        XCTAssertEqual(try Data(contentsOf: text), payload)
        XCTAssertEqual(try Data(contentsOf: target.appendingPathComponent("notes.txt")), payload)
    }
}
