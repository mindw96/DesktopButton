import XCTest
@testable import OneButton

@MainActor
final class AttachmentShelfTests: XCTestCase {
    private func fixture() async throws -> (DesktopStore, AttachmentShelf) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let suite = "AttachmentShelfTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            try FileManager.default.removeItem(at: root)
        }
        for name in ["Home", "Home/Nested", "Favorite"] {
            let folder = root.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(name.utf8).write(to: folder.appendingPathComponent("same.txt"))
        }
        let main = root.appendingPathComponent("Home", isDirectory: true)
        defaults.set(try main.bookmarkData(options: [.withSecurityScope]), forKey: "desktopBookmark")
        _ = try DesktopAccess(defaults: defaults).addFavorite(root.appendingPathComponent("Favorite", isDirectory: true))
        let store = DesktopStore(defaults: defaults)
        await store.refresh()
        return (store, AttachmentShelf(store: store))
    }

    func testSameNameAcrossFoldersDeduplicatesByEntryAndPreservesOrderAndOriginals() async throws {
        let (store, shelf) = try await fixture()
        let home = try XCTUnwrap(store.items.first { !$0.isDirectory })
        XCTAssertTrue(shelf.add([home, home]))
        XCTAssertTrue(shelf.add([home]))
        await store.navigate(.child(try XCTUnwrap(store.subfolders.first)))
        let nested = try XCTUnwrap(store.items.first)
        shelf.add([nested])
        await store.navigate(.root(try XCTUnwrap(store.favorites.first).id))
        let favorite = try XCTUnwrap(store.items.first)
        shelf.add([favorite])
        await store.setFilter(FolderFilter(query: "nothing"))
        XCTAssertEqual(shelf.validatedURLs(), [home.url, nested.url, favorite.url])
        shelf.remove(nested)
        XCTAssertEqual(shelf.validatedURLs(), [home.url, favorite.url])
        shelf.clear()
        XCTAssertEqual(shelf.validatedURLs(), [])
        for file in [home, nested, favorite] {
            XCTAssertEqual(file.fileIdentity, FileIdentity(file.url))
        }
    }

    func testHiddenSelectionAndLinksRejectTheWholeAdd() async throws {
        let (store, shelf) = try await fixture()
        let file = try XCTUnwrap(store.items.first { !$0.isDirectory })
        let link = file.url.deletingLastPathComponent().appendingPathComponent("shortcut")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file.url)
        await store.refresh()
        let shortcut = try XCTUnwrap(store.items.first { $0.url == link })
        XCTAssertFalse(shelf.add([file, shortcut]))
        XCTAssertTrue(shelf.files.isEmpty)
        await store.setFilter(FolderFilter(kind: .folders))
        shelf.add([try XCTUnwrap(store.items.first), file])
        XCTAssertTrue(shelf.files.isEmpty)
    }

    func testReplacedFileBlocksEverythingUntilRemovedAndExplicitlyAddedAgain() async throws {
        let (store, shelf) = try await fixture()
        let file = try XCTUnwrap(store.items.first { !$0.isDirectory })
        let folder = try XCTUnwrap(store.subfolders.first)
        shelf.add([folder, file])
        try Data([1]).write(to: file.url, options: .atomic)
        XCTAssertNil(shelf.validatedURLs())
        XCTAssertEqual(shelf.invalid, [try XCTUnwrap(file.selectionKey)])
        XCTAssertNotNil(store.errorMessage)
        await store.refresh()
        let replacement = try XCTUnwrap(store.items.first { !$0.isDirectory })
        shelf.add([replacement])
        XCTAssertNil(shelf.validatedURLs())
        shelf.remove(file)
        XCTAssertEqual(shelf.validatedURLs(), [folder.url])
        shelf.add([replacement])
        XCTAssertEqual(shelf.validatedURLs(), [folder.url, replacement.url])
        XCTAssertTrue(shelf.invalid.isEmpty)
        XCTAssertNil(store.errorMessage)
    }

    func testReplacedParentBlocksEvenTheSameFileAtTheSamePath() async throws {
        let (store, shelf) = try await fixture()
        let child = try XCTUnwrap(store.subfolders.first)
        await store.navigate(.child(child))
        let item = try XCTUnwrap(store.items.first)
        shelf.add([item])
        await store.navigate(.root(try XCTUnwrap(store.favorites.first).id))
        let moved = child.url.deletingLastPathComponent().appendingPathComponent("Saved", isDirectory: true)
        try FileManager.default.moveItem(at: child.url, to: moved)
        try FileManager.default.createDirectory(at: child.url, withIntermediateDirectories: false)
        try FileManager.default.moveItem(at: moved.appendingPathComponent(item.url.lastPathComponent), to: item.url)
        XCTAssertEqual(FileIdentity(item.url), item.fileIdentity)
        XCTAssertNil(shelf.validatedURLs())
        XCTAssertEqual(shelf.invalid, [try XCTUnwrap(item.selectionKey)])
    }

    func testDeletedItemDoesNotSilentlyDropOutOfMultiFolderExport() async throws {
        let (store, shelf) = try await fixture()
        let original = try XCTUnwrap(store.items.first { !$0.isDirectory })
        shelf.add([original])
        await store.navigate(.root(try XCTUnwrap(store.favorites.first).id))
        let other = try XCTUnwrap(store.items.first)
        shelf.add([other])
        try FileManager.default.removeItem(at: original.url)
        XCTAssertNil(shelf.validatedURLs())
        XCTAssertEqual(shelf.invalid, [try XCTUnwrap(original.selectionKey)])
        XCTAssertEqual(shelf.files.count, 2)
        shelf.remove(original)
        XCTAssertEqual(shelf.validatedURLs(), [other.url])
    }

    func testRevokingInactiveFavoriteAndChangingMainConnectionInvalidateOnlyTheirOwnEntries() async throws {
        let (store, shelf) = try await fixture()
        let home = try XCTUnwrap(store.items.first { !$0.isDirectory })
        let nested = try XCTUnwrap(store.subfolders.first)
        shelf.add([home])
        let id = try XCTUnwrap(store.favorites.first).id
        await store.navigate(.root(id))
        let favorite = try XCTUnwrap(store.items.first)
        shelf.add([favorite])
        await store.navigate(.root(nil))
        await store.removeFavorite(id: id)
        XCTAssertNil(shelf.validatedURLs())
        XCTAssertEqual(shelf.invalid, [try XCTUnwrap(favorite.selectionKey)])
        shelf.remove(favorite)
        XCTAssertEqual(shelf.validatedURLs(), [home.url])
        let changed = await store.chooseFolder { _ in nested.url }
        XCTAssertTrue(changed)
        XCTAssertNil(shelf.validatedURLs())
        XCTAssertEqual(shelf.invalid, [try XCTUnwrap(home.selectionKey)])
    }
}
