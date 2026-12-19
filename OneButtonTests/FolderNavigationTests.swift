import XCTest
@testable import OneButton

@MainActor
final class FolderNavigationTests: XCTestCase {
    private func fixture() async throws -> (DesktopStore, URL, UserDefaults) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let suite = "FolderNavigationTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            try FileManager.default.removeItem(at: root)
        }
        for name in ["Home/Notes/2026", "Other/Notes", "Third/Notes"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        let primary = root.appendingPathComponent("Home", isDirectory: true)
        for name in ["Home", "Home/Notes/2026", "Other", "Third"] {
            try Data(name.utf8).write(to: root.appendingPathComponent(name + "/sample.pdf"))
        }
        defaults.set(try primary.bookmarkData(options: [.withSecurityScope]), forKey: "desktopBookmark")
        let connections = DesktopAccess(defaults: defaults)
        for name in ["Other", "Third"] {
            _ = try connections.addFavorite(root.appendingPathComponent(name, isDirectory: true))
        }
        let store = DesktopStore(defaults: defaults)
        await store.refresh()
        return (store, root, defaults)
    }

    func testHistoryUsesFolderIdentityAndClearsOnlyTheFileFilter() async throws {
        let (store, _, _) = try await fixture()
        let home = try XCTUnwrap(store.folderURL)
        let notes = try XCTUnwrap(store.subfolders.first)
        await store.setSortCriterion(.size)
        store.sortDirection = .descending
        await store.setFilter(FolderFilter(kind: .pdf))
        XCTAssertEqual(store.items.map(\.name), ["sample.pdf"])
        await store.navigate(.child(notes))
        XCTAssertEqual(store.filter, FolderFilter())
        XCTAssertEqual(store.items.map(\.name), ["2026"])
        await store.navigate(.child(try XCTUnwrap(store.items.first)))
        let file = try XCTUnwrap(store.items.first)
        XCTAssertEqual(file.size, "Home/Notes/2026".utf8.count)
        XCTAssertEqual(store.dragURLs(for: [file]), [file.url])
        await store.navigate(.back)
        XCTAssertEqual(store.folderURL, notes.url)
        XCTAssertTrue(store.canGoForward)
        XCTAssertTrue(store.dragURLs(for: [file]).isEmpty)
        await store.navigate(.forward)
        XCTAssertEqual(store.location.path.map(\.name), ["Notes", "2026"])
        await store.navigate(.ancestor(0))
        XCTAssertEqual(store.folderURL, home)
        await store.navigate(.back)
        await store.navigate(.root(try XCTUnwrap(store.favorites.first).id))
        XCTAssertFalse(store.canGoForward)
        XCTAssertEqual(store.sortDirection, .descending)
        XCTAssertTrue(store.dragURLs(for: [file]).isEmpty)
        await store.navigate(.back)
        XCTAssertEqual(store.dragURLs(for: [file]), [file.url])
    }

    func testDisclosureDoesNotNavigateAndBranchesCannotCrossRootsOrFollowReplacements() async throws {
        let (store, root, _) = try await fixture()
        let main = store.location
        let steps = try await store.folders(in: main)
        let notes = FolderLocation(path: [try XCTUnwrap(steps.first)])
        let children = try await store.folders(in: notes)
        XCTAssertEqual(children.map(\.name), ["2026"])
        XCTAssertEqual(store.location, main)
        XCTAssertFalse(store.canGoBack)
        let branch = FolderLocation(path: notes.path + children)
        await store.navigate(.branch(branch))
        XCTAssertEqual(store.location, branch)
        XCTAssertEqual(store.items.map(\.name), ["sample.pdf"])
        await store.navigate(.root(try XCTUnwrap(store.favorites.first).id))
        let favorite = store.location
        await store.navigate(.branch(notes))
        XCTAssertEqual(store.location, favorite)
        await store.navigate(.root(nil))
        let url = root.appendingPathComponent("Home/Notes")
        try FileManager.default.moveItem(at: url, to: root.appendingPathComponent("Saved"))
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        await store.navigate(.branch(notes))
        XCTAssertEqual(store.location, main)
        XCTAssertNotNil(store.errorMessage)
    }

    func testRemovalAndRelaunchKeepThePrimaryAndOtherFavoritesIntact() async throws {
        let (store, root, defaults) = try await fixture()
        let home = store.folderURL
        let other = try XCTUnwrap(store.favorites.first)
        let third = try XCTUnwrap(store.favorites.last)
        await store.navigate(.root(other.id))
        await store.navigate(.root(third.id))
        await store.removeFavorite(id: other.id)
        XCTAssertEqual(store.location.favoriteID, third.id)
        await store.navigate(.back)
        XCTAssertEqual(store.folderURL, home)
        await store.navigate(.forward)
        await store.navigate(.child(try XCTUnwrap(store.subfolders.first)))
        let relaunched = DesktopStore(defaults: defaults)
        await relaunched.refresh()
        XCTAssertEqual(relaunched.folderURL, home)
        XCTAssertEqual(relaunched.favorites.map(\.id), [third.id])
        await store.removeFavorite(id: third.id)
        XCTAssertEqual(store.folderURL, home)
        XCTAssertFalse(store.canGoBack)
        XCTAssertFalse(store.canGoForward)
        XCTAssertTrue(store.favorites.isEmpty)
        for name in ["Other", "Third"] {
            XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent(name + "/sample.pdf")), Data(name.utf8))
        }
    }

    func testShortcutsAlwaysStartFromPrimaryAndFreshHistory() async throws {
        let (store, _, _) = try await fixture()
        let home = store.folderURL
        let session = MenuSession(store: store)
        await store.navigate(.root(try XCTUnwrap(store.favorites.first).id))
        await store.navigate(.child(try XCTUnwrap(store.subfolders.first)))
        session.prepareShortcut(FolderFilter(kind: .pdf))
        await store.refresh(applying: session.filter)
        XCTAssertEqual(store.folderURL, home)
        XCTAssertEqual(store.items.map(\.name), ["sample.pdf"])
        XCTAssertFalse(store.canGoBack)
        XCTAssertFalse(store.canGoForward)
    }

    func testChangedDestinationFailsInPlaceAndStaleHistoryCannotTrapTheUser() async throws {
        let (store, root, _) = try await fixture()
        let notes = try XCTUnwrap(store.subfolders.first)
        await store.navigate(.child(notes))
        await store.navigate(.root(try XCTUnwrap(store.favorites.first).id))
        let current = store.folderURL
        let items = store.items
        try FileManager.default.moveItem(at: notes.url, to: root.appendingPathComponent("Original"))
        try FileManager.default.createDirectory(at: notes.url, withIntermediateDirectories: false)
        await store.navigate(.back)
        XCTAssertNotNil(store.errorMessage)
        XCTAssertEqual(store.folderURL, current)
        XCTAssertEqual(store.items, items)
        await store.navigate(.back)
        XCTAssertEqual(store.folderURL?.lastPathComponent, "Home")
        XCTAssertNil(store.errorMessage)
        await store.navigate(.child(notes))
        XCTAssertEqual(store.folderURL?.lastPathComponent, "Home")
        XCTAssertFalse(store.canGoBack)
    }

    func testPathBarUsesDepthForRepeatedNamesAndStartsAtTheVolume() async throws {
        let (store, _, _) = try await fixture()
        let home = try XCTUnwrap(store.folderURL)
        let nested = home.appendingPathComponent("Notes/Notes", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: false)
        let parts = FolderPathBar.path(to: nested, depth: 2)
        XCTAssertEqual(parts.suffix(4).map(\.id), [-1, 0, 1, 2])
        XCTAssertEqual(parts.suffix(3).map(\.name), ["Home", "Notes", "Notes"])
        XCTAssertEqual(parts.suffix(3).first?.url.path, home.path)
        XCTAssertEqual(parts.last?.url, nested)
        XCTAssertNil(FolderPathBar.parent(of: try XCTUnwrap(parts.first).url))
        XCTAssertNil(FolderPathBar.parent(of: URL(fileURLWithPath: "/Volumes/External", isDirectory: true)))
        await store.navigate(.child(try XCTUnwrap(store.subfolders.first)))
        await store.navigate(.child(try XCTUnwrap(store.items.first { $0.name == "Notes" })))
        await store.navigate(.ancestor(1))
        XCTAssertEqual(store.folderURL?.path, nested.deletingLastPathComponent().path)
        await store.navigate(.back)
        XCTAssertEqual(store.folderURL?.path, nested.path)
    }

    func testParentCanReuseAnExistingConnectionWithoutChangingThePrimary() async throws {
        let (_, root, defaults) = try await fixture()
        let main = DesktopAccess(defaults: defaults)
        let nested = try main.addFavorite(root.appendingPathComponent("Home/Notes/2026", isDirectory: true))
        let store = DesktopStore(defaults: defaults)
        await store.refresh()
        let home = try XCTUnwrap(store.folderURL)
        let notes = home.appendingPathComponent("Notes", isDirectory: true)
        XCTAssertEqual(try main.steps(to: notes)?.map(\.name), ["Notes"])
        XCTAssertNil(try main.steps(to: home.deletingLastPathComponent()))
        XCTAssertNil(try main.steps(to: root.appendingPathComponent("Home Copy")))
        await store.navigate(.root(nested.id))
        let old = store.location
        await store.navigate(.enclosing(notes)) { XCTFail("Unexpected prompt for the connected folder") }
        XCTAssertEqual(store.folderURL?.path, notes.path)
        XCTAssertNil(store.location.favoriteID)
        XCTAssertEqual(store.location.path.map(\.name), ["Notes"])
        await store.navigate(.back)
        XCTAssertEqual(store.location, old)
        await store.navigate(.enclosing(home))
        XCTAssertEqual(store.folderURL, home)
        XCTAssertEqual(store.location, FolderLocation())
    }

    func testTemporaryParentAccessDoesNotBecomeAPersistentFavorite() async throws {
        let (store, root, defaults) = try await fixture()
        let saved = store.favorites
        let parent = try DesktopAccess.folderRecord(root)
        let transient = DesktopAccess(defaults: defaults, favoriteID: parent.id, temporaryBookmark: parent.bookmark)
        let listing = try await transient.loadFolder()
        XCTAssertTrue(listing?.items.contains(where: { $0.name == "Home" }) == true)
        XCTAssertEqual(transient.favorites, saved)
        let relaunched = DesktopAccess(defaults: defaults, favoriteID: parent.id)
        XCTAssertFalse(relaunched.hasBookmark)
        let unavailable = try await relaunched.loadFolder()
        XCTAssertNil(unavailable)
        XCTAssertEqual(DesktopAccess(defaults: defaults).primaryName, "Home")
    }

    func testSidebarGridAdaptsWithoutChangingTheWindow() {
        for width: CGFloat in [300, 340, 440, 600, 960] {
            let available = width - DesktopLayout.sidebarWidth(for: width) - 1
            XCTAssertGreaterThanOrEqual(available, 190)
            let columns = DesktopLayout.columnCount(for: available)
            XCTAssertLessThan(columns, DesktopLayout.columnCount(for: width))
            XCTAssertEqual(DesktopLayout.grid.selectionIndex(from: 0, direction: .down,
                                                              itemCount: 12, columnCount: columns), columns)
        }
    }
}
