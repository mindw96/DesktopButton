import XCTest
@testable import OneButton

@MainActor
final class FolderPreferencesTests: XCTestCase {
    private func fixture() async throws -> (DesktopStore, URL, UserDefaults) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let suite = "FolderPreferencesTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            try FileManager.default.removeItem(at: root)
        }
        for name in ["Home/Z", "Home/.hidden", "Home/Z/.nested", "Other/Child", "Third"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        for path in ["Home/A.txt", "Home/.env", "Home/.hidden/secret", "Other/Child/Test.pdf"] {
            try Data(path.utf8).write(to: root.appendingPathComponent(path))
        }
        let home = root.appendingPathComponent("Home", isDirectory: true)
        defaults.set(try home.bookmarkData(options: [.withSecurityScope]), forKey: "desktopBookmark")
        let connections = DesktopAccess(defaults: defaults)
        for name in ["Other", "Third"] {
            _ = try connections.addFavorite(root.appendingPathComponent(name, isDirectory: true))
        }
        let store = DesktopStore(defaults: defaults)
        await store.refresh()
        return (store, root, defaults)
    }

    func testRecentFoldersAndFavoriteShortcutsRespectRemovedConnections() async throws {
        let (store, _, _) = try await fixture()
        let favorite = try XCTUnwrap(store.favorites.first { $0.name == "Other" })
        await store.navigate(.root(favorite.id))
        let other = store.location
        await store.navigate(.child(try XCTUnwrap(store.items.first)))
        let child = store.location
        await store.navigate(.root(nil))
        XCTAssertEqual(store.recentFolders, [child, other])
        await store.navigate(.recent(child))
        XCTAssertEqual(store.items.map(\.name), ["Test.pdf"])
        XCTAssertFalse(store.recentFolders.contains(child))
        XCTAssertTrue(store.prepareFavoriteShortcut(favorite.id))
        await store.refresh()
        XCTAssertEqual(store.location, other)
        XCTAssertTrue(store.recentFolders.isEmpty)
        XCTAssertEqual(store.items.map(\.name), ["Child"])
        await store.removeFavorite(id: favorite.id)
        XCTAssertFalse(store.prepareFavoriteShortcut(favorite.id))
        await store.navigate(.recent(child))
        XCTAssertEqual(store.location, FolderLocation())
    }

    func testFoldersFirstGroupsItemsInEitherDirectionWithoutReloading() async throws {
        let suite = "FolderPreferencesTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = URL(fileURLWithPath: "/sample")
        let entries = (0..<300).map { index in
            DesktopItem(url: root.appendingPathComponent("\(index)"), name: "\(index)",
                        isDirectory: index >= 298, size: index >= 298 ? nil : index)
        }
        var reads = 0
        let store = DesktopStore(defaults: defaults) { _ in
            reads += 1
            return (root, entries)
        }
        await store.refresh()
        await store.setSortCriterion(.size)
        XCTAssertFalse(store.foldersFirst)
        store.foldersFirst = true
        for direction in [DesktopSortDirection.ascending, .descending] {
            store.sortDirection = direction
            let deadline = Date().addingTimeInterval(5)
            while store.isProjecting && Date() < deadline { await Task.yield() }
            XCTAssertFalse(store.isProjecting)
            XCTAssertTrue(store.items.prefix(2).allSatisfy(\.isDirectory))
            XCTAssertEqual(store.items.dropFirst(2).first?.size, direction == .ascending ? 0 : 297)
        }
        XCTAssertEqual(reads, 2)
    }

    func testHiddenFilesStayInSyncWithTreeAndAreClearedBeforeReopening() async throws {
        let (store, _, defaults) = try await fixture()
        store.restoreLastFolder = true
        let visible = store.items
        XCTAssertEqual(visible.map(\.name), ["A.txt", "Z"])
        await store.toggleHiddenFiles()
        let hiddenFolder = try XCTUnwrap(store.items.first { $0.isDirectory && $0.isHidden })
        XCTAssertTrue(store.items.contains { $0.url.lastPathComponent == ".env" && $0.isHidden })
        let steps = try await store.folders(in: store.location)
        let branch = FolderLocation(path: [try XCTUnwrap(steps.first { $0.name == "Z" })])
        let children = try await store.folders(in: branch)
        XCTAssertTrue(children.contains { $0.name == ".nested" })
        await store.toggleHiddenFiles()
        XCTAssertEqual(store.items, visible)
        let hiddenAgain = try await store.folders(in: branch)
        XCTAssertFalse(hiddenAgain.contains { $0.name == ".nested" })
        await store.toggleHiddenFiles()
        await store.navigate(.child(hiddenFolder))
        XCTAssertEqual(store.items.map(\.name), ["secret"])
        store.resetHiddenFiles()
        XCTAssertFalse(store.showHiddenFiles)
        XCTAssertTrue(store.items.isEmpty)
        await store.refresh()
        XCTAssertEqual(store.items, visible)
        let relaunched = DesktopStore(defaults: defaults)
        await relaunched.refresh()
        XCTAssertEqual(relaunched.items, visible)
    }

    func testSettingsFollowFavoriteIdentityAndPreserveGlobalDefaults() async throws {
        let (store, _, defaults) = try await fixture()
        store.layout = .grid
        store.iconSize = .small
        store.rememberFolderSettings = true
        await store.setSortCriterion(.modified)
        let favorite = try XCTUnwrap(store.favorites.first)
        await store.navigate(.root(favorite.id))
        XCTAssertEqual(store.sortCriterion, .name)
        store.layout = .list
        store.iconSize = .large
        store.sortDirection = .descending
        store.foldersFirst = true
        await store.setSortCriterion(.size)
        await store.navigate(.child(try XCTUnwrap(store.subfolders.first)))
        XCTAssertNotNil(store.items.first?.size)
        await store.navigate(.root(nil))
        XCTAssertEqual(store.sortCriterion, .modified)
        XCTAssertNotNil(store.items.first?.modifiedDate)
        XCTAssertEqual(store.layout, .grid)
        XCTAssertEqual(store.iconSize, .small)
        XCTAssertFalse(store.foldersFirst)
        XCTAssertTrue(store.moveFavorite(id: favorite.id, to: 1, order: store.favorites.map(\.id)))
        let restored = DesktopStore(defaults: defaults)
        await restored.refresh()
        await restored.navigate(.root(favorite.id))
        XCTAssertEqual(restored.layout, .list)
        XCTAssertEqual(restored.iconSize, .large)
        XCTAssertEqual(restored.sortCriterion, .size)
        XCTAssertEqual(restored.sortDirection, .descending)
        XCTAssertTrue(restored.foldersFirst)
        restored.rememberFolderSettings = false
        XCTAssertEqual(restored.layout, .grid)
        XCTAssertEqual(restored.iconSize, .small)
        XCTAssertEqual(restored.sortCriterion, .name)
        XCTAssertEqual(restored.sortDirection, .ascending)
        XCTAssertFalse(restored.foldersFirst)
    }

    func testLastFolderRestoreVerifiesEachStepAndShortcutsStillUsePrimary() async throws {
        let (store, root, defaults) = try await fixture()
        store.restoreLastFolder = true
        let favorite = try XCTUnwrap(store.favorites.first)
        await store.navigate(.root(favorite.id))
        let child = try XCTUnwrap(store.subfolders.first)
        await store.navigate(.child(child))
        let reopened = DesktopStore(defaults: defaults)
        await reopened.refresh()
        XCTAssertEqual(reopened.folderURL, child.url)
        XCTAssertFalse(reopened.canGoBack)
        let shortcut = DesktopStore(defaults: defaults)
        shortcut.returnToPrimary()
        await shortcut.refresh()
        XCTAssertEqual(shortcut.folderURL?.lastPathComponent, "Home")
        try FileManager.default.moveItem(at: child.url, to: root.appendingPathComponent("Moved"))
        try FileManager.default.createDirectory(at: child.url, withIntermediateDirectories: false)
        let replaced = DesktopStore(defaults: defaults)
        await replaced.refresh()
        XCTAssertEqual(replaced.folderURL?.lastPathComponent, "Home")
        XCTAssertNil(replaced.errorMessage)
        XCTAssertNil(defaults.data(forKey: "lastFolder"))
    }

    func testRemovingFavoriteClearsItsPreferencesAndStartupRecord() async throws {
        let (store, _, defaults) = try await fixture()
        store.restoreLastFolder = true
        store.rememberFolderSettings = true
        let favorite = try XCTUnwrap(store.favorites.first)
        await store.navigate(.root(favorite.id))
        store.layout = .grid
        await store.removeFavorite(id: favorite.id)
        XCTAssertNil(defaults.dictionary(forKey: "folderSettings." + favorite.id))
        XCTAssertNil(defaults.data(forKey: "lastFolder"))
        XCTAssertEqual(store.layout, .list)
        XCTAssertTrue(store.restoreLastFolder)
        store.restoreLastFolder = false
        XCTAssertNil(defaults.data(forKey: "lastFolder"))
    }
}
