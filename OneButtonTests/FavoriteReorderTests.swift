import XCTest
@testable import OneButton

@MainActor
final class FavoriteReorderTests: XCTestCase {
    private func fixture() throws -> (DesktopStore, UserDefaults) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let suite = "FavoriteReorderTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            try FileManager.default.removeItem(at: root)
        }
        let access = DesktopAccess(defaults: defaults)
        for name in ["Home", "A/Notes", "B/Notes", "Other"] {
            let folder = root.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: folder.appendingPathComponent("Nested"), withIntermediateDirectories: true)
            if name == "Home" {
                defaults.set(try folder.bookmarkData(options: [.withSecurityScope]), forKey: "desktopBookmark")
            } else {
                _ = try access.addFavorite(folder)
            }
        }
        return (DesktopStore(defaults: defaults), defaults)
    }

    func testMovingActiveFavoritePreservesNestedLocationHistoryAndMainFolder() async throws {
        let (store, defaults) = try fixture()
        await store.refresh()
        let home = store.folderURL
        let original = store.favorites
        XCTAssertEqual(original.count, 3)
        let order = original.map(\.id)
        await store.navigate(.root(order[0]))
        await store.navigate(.child(try XCTUnwrap(store.subfolders.first)))
        let nested = store.location
        await store.navigate(.root(order[1]))
        await store.navigate(.back)
        XCTAssertTrue(store.moveFavorite(id: order[0], to: 2, order: order))
        XCTAssertEqual(store.location, nested)
        XCTAssertEqual(store.favorites, [original[1], original[2], original[0]])
        let restored = DesktopStore(defaults: defaults)
        await restored.refresh()
        XCTAssertEqual(restored.favorites, store.favorites)
        XCTAssertEqual(restored.folderURL, home)
        await store.navigate(.forward)
        XCTAssertEqual(store.location.favoriteID, order[1])
        await store.navigate(.back)
        XCTAssertEqual(store.location, nested)
        XCTAssertTrue(store.moveFavorite(id: order[0], to: 0, order: store.favorites.map(\.id)))
        XCTAssertEqual(store.favorites, original)
    }

    func testRejectsUnknownStaleOrInvalidMovesWithoutOverwritingFavorites() throws {
        let (store, defaults) = try fixture()
        let order = store.favorites.map(\.id)
        let saved = defaults.data(forKey: "favoriteFolders")
        for index in [-1, 0, order.count] {
            XCTAssertFalse(store.moveFavorite(id: order[0], to: index, order: order))
        }
        XCTAssertFalse(store.moveFavorite(id: "unknown", to: 1, order: order))
        XCTAssertFalse(store.moveFavorite(id: order[0], to: 1, order: order.reversed()))
        XCTAssertEqual(defaults.data(forKey: "favoriteFolders"), saved)

        let other = DesktopAccess(defaults: defaults)
        other.removeFavorite(id: order[2])
        XCTAssertFalse(store.moveFavorite(id: order[0], to: 1, order: order))
        XCTAssertEqual(other.favorites.map(\.id), Array(order.prefix(2)))
        let unreadable = Data("invalid".utf8)
        defaults.set(unreadable, forKey: "favoriteFolders")
        XCTAssertFalse(store.moveFavorite(id: order[0], to: 1, order: order))
        XCTAssertNotNil(store.errorMessage)
        XCTAssertEqual(defaults.data(forKey: "favoriteFolders"), unreadable)
    }

    func testReorderKeepsARecentlyRefreshedBookmark() async throws {
        let (store, defaults) = try fixture()
        let first = try XCTUnwrap(store.favorites.first)
        let old = URL(fileURLWithPath: first.path, isDirectory: true)
        let new = old.deletingLastPathComponent().appendingPathComponent("Renamed", isDirectory: true)
        try FileManager.default.moveItem(at: old, to: new)
        let other = DesktopAccess(defaults: defaults, favoriteID: first.id)
        _ = try await other.loadFolder()
        let refreshed = try XCTUnwrap(other.favorites.first)
        XCTAssertEqual(refreshed.name, "Renamed")
        XCTAssertTrue(store.moveFavorite(id: first.id, to: 2, order: store.favorites.map(\.id)))
        XCTAssertEqual(store.favorites.last, refreshed)
        XCTAssertEqual(other.favorites.last, refreshed)
    }
}
