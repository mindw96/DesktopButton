import Foundation
import XCTest
@testable import OneButton

@MainActor
final class FolderAccessTests: XCTestCase {
    private let fm = FileManager.default
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let suite = "OneButton.Tests.\(UUID().uuidString)"
    private lazy var defaults = UserDefaults(suiteName: suite)!

    private func directory(_ name: String) throws -> URL {
        let folder = root.appendingPathComponent(name, isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func cleanUp() {
        defaults.removePersistentDomain(forName: suite)
        try? fm.removeItem(at: root)
    }

    private func step(_ url: URL) throws -> FolderStep {
        FolderStep(name: url.lastPathComponent, identity: try XCTUnwrap(FileIdentity(url)))
    }

    func testFavoritePersistsWithoutChangingPrimaryOrDeletingFiles() async throws {
        defer { cleanUp() }
        let primary = try directory("Primary")
        let folder = try directory("Favorite")
        let file = folder.appendingPathComponent("keep.txt")
        try Data("keep".utf8).write(to: file)
        let legacy = try primary.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess])
        defaults.set(legacy, forKey: "desktopBookmark")
        let access = DesktopAccess(defaults: defaults)
        XCTAssertThrowsError(try access.addFavorite(primary)) { error in
            guard case DesktopAccess.AccessError.duplicatePrimary = error else { return XCTFail("\(error)") }
        }
        _ = try await access.loadFolder()
        let favorite = try access.addFavorite(folder)
        let namesake = try access.addFavorite(directory("Other/Favorite"))
        XCTAssertEqual(try access.addFavorite(folder).id, favorite.id)
        XCTAssertNotEqual(namesake.id, favorite.id)
        XCTAssertEqual(access.favorites.map(\.id), [favorite.id, namesake.id])
        XCTAssertEqual(access.primaryName, "Primary")
        XCTAssertEqual(access.primaryIdentity, DesktopAccess.folderIdentity(at: primary))
        XCTAssertEqual(access.connectedFolderIdentity, access.primaryIdentity)
        XCTAssertEqual(defaults.data(forKey: "desktopBookmark"), legacy)
        XCTAssertNil(defaults.data(forKey: "desktopWritableBookmark"))

        let restored = DesktopAccess(defaults: defaults, favoriteID: favorite.id)
        let snapshot = try await restored.loadFolder()
        XCTAssertEqual(snapshot?.items.map(\.name), ["keep.txt"])
        XCTAssertEqual(restored.connectedFolderIdentity, favorite.id)
        restored.removeFavorite(id: favorite.id)
        XCTAssertEqual(access.favorites, [namesake])
        XCTAssertNil(restored.connectedFolderIdentity)
        XCTAssertFalse(restored.hasBookmark)
        let removed = try await restored.loadFolder()
        XCTAssertNil(removed)
        XCTAssertEqual(try Data(contentsOf: file), Data("keep".utf8))
        XCTAssertEqual(defaults.data(forKey: "desktopBookmark"), legacy)
    }

    func testRenamedFavoriteUpdatesNameAndRejectsMismatchedBookmark() async throws {
        defer { cleanUp() }
        let folder = try directory("Old")
        let favorite = try DesktopAccess(defaults: defaults).addFavorite(folder)
        let renamed = root.appendingPathComponent("Renamed", isDirectory: true)
        try fm.moveItem(at: folder, to: renamed)
        let access = DesktopAccess(defaults: defaults, favoriteID: favorite.id)
        let snapshot = try await access.loadFolder()
        XCTAssertEqual(snapshot?.url.standardizedFileURL, renamed.standardizedFileURL)
        XCTAssertEqual(access.favorites.first?.name, "Renamed")
        XCTAssertEqual(access.favorites.first?.path, snapshot?.url.path)
        XCTAssertNil(defaults.data(forKey: "desktopBookmark"))

        let other = try directory("Other")
        let mismatched = FavoriteFolder(id: favorite.id, name: favorite.name, path: favorite.path,
                                        bookmark: try other.bookmarkData(options: [.withSecurityScope]))
        defaults.set(try PropertyListEncoder().encode([mismatched]), forKey: "favoriteFolders")
        do {
            _ = try await access.loadFolder()
            XCTFail("Accepted a bookmark for a different folder")
        } catch DesktopAccess.AccessError.permissionDenied {}
        XCTAssertNil(access.connectedFolderIdentity)
        XCTAssertEqual(access.favorites, [mismatched])
    }

    func testInvalidSavedDataIsNotOverwritten() throws {
        defer { cleanUp() }
        let invalid = Data("invalid".utf8)
        defaults.set(invalid, forKey: "favoriteFolders")
        let folder = try directory("New")
        let access = DesktopAccess(defaults: defaults)
        XCTAssertThrowsError(try access.addFavorite(folder)) { error in
            guard case DesktopAccess.AccessError.invalidFavorites = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(defaults.data(forKey: "favoriteFolders"), invalid)
    }

    func testNestedActionsRejectReplacedAncestorEvenWhenLeafIsUnchanged() async throws {
        defer { cleanUp() }
        let parent = try directory("Parent")
        let leaf = try directory("Parent/Leaf")
        try Data().write(to: leaf.appendingPathComponent("note.txt"))
        let favorite = try DesktopAccess(defaults: defaults).addFavorite(root)
        let access = DesktopAccess(defaults: defaults, favoriteID: favorite.id)
        let path = try [step(parent), step(leaf)]
        let snapshot = try await access.loadFolder(includeModifiedDate: true, path: path)
        let folder = try XCTUnwrap(snapshot?.url)
        let item = try XCTUnwrap(snapshot?.items.first)
        XCTAssertNotNil(item.modifiedDate)
        XCTAssertEqual(access.connectedFolderIdentity, favorite.id)
        XCTAssertTrue(access.validate(path: path, folder: folder))
        XCTAssertFalse(access.validate(path: path, folder: parent))
        var launches: [URL] = []
        try await access.open(item, in: folder, path: path) { launches.append($0) }
        // Exercise the nested Trash destination check without sending a file to the system Trash.
        try await access.moveToTrash([], in: folder, path: path)

        let old = root.appendingPathComponent("Old", isDirectory: true)
        try fm.moveItem(at: parent, to: old)
        _ = try directory("Parent")
        try fm.moveItem(at: old.appendingPathComponent("Leaf", isDirectory: true), to: leaf)
        XCTAssertEqual(FileIdentity(leaf), path.last?.identity)
        XCTAssertEqual(FileIdentity(item.url), item.fileIdentity)
        XCTAssertFalse(access.validate(path: path, folder: folder))
        do {
            try await access.open(item, in: folder, path: path) { launches.append($0) }
            XCTFail("Opened through a replacement parent")
        } catch DesktopAccess.AccessError.changedFolder {}
        XCTAssertEqual(launches, [item.url])
        do {
            try await access.moveToTrash([], in: folder, path: path)
            XCTFail("Accepted a replacement parent for Trash")
        } catch DesktopAccess.AccessError.changedFolder {}
        do {
            _ = try await access.loadFolder(path: path)
            XCTFail("Enumerated through a replacement parent")
        } catch DesktopAccess.AccessError.changedFolder {}
    }

    func testOnlySinglePlainDirectoryComponentsCanBeEntered() async throws {
        defer { cleanUp() }
        let folder = try directory("Folder")
        let child = try directory("Folder/Child")
        let package = try directory("Folder/Example.app")
        let link = folder.appendingPathComponent("Link")
        try fm.createSymbolicLink(at: link, withDestinationURL: child)
        let file = folder.appendingPathComponent("file")
        try Data().write(to: file)
        defaults.set(try folder.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess]),
                     forKey: "desktopBookmark")
        let access = DesktopAccess(defaults: defaults)
        let childStep = try step(child)
        let snapshot = try await access.loadFolder(path: [childStep])
        let connected = try XCTUnwrap(snapshot?.url)
        do {
            try await access.moveToTrash([], in: connected, path: [childStep])
            XCTFail("A nested folder gained write access")
        } catch DesktopAccess.AccessError.reconnectForTrash {}
        let invalid = try [
            step(link), step(package), step(file),
            FolderStep(name: ".", identity: XCTUnwrap(FileIdentity(folder))),
            FolderStep(name: "..", identity: XCTUnwrap(FileIdentity(root))),
            FolderStep(name: "../Folder/Child", identity: childStep.identity),
            FolderStep(name: "Child\0other", identity: childStep.identity)
        ]
        for entry in invalid {
            do {
                _ = try await access.loadFolder(path: [entry])
                XCTFail("Entered \(entry.name)")
            } catch DesktopAccess.AccessError.changedFolder {}
        }
    }
}
