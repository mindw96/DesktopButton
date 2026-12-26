import AppKit
import XCTest
@testable import OneButton

@MainActor
final class FileCommandTests: XCTestCase {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let suite = "OneButton.Tests.\(UUID().uuidString)"
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private let fm = FileManager.default

    private func fixture() async throws -> DesktopStore {
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        try Data([1]).write(to: folder.appendingPathComponent("first"))
        try Data([2]).write(to: folder.appendingPathComponent("second"))
        let bookmark = try folder.bookmarkData(options: [.withSecurityScope])
        defaults.set(bookmark, forKey: "desktopBookmark")
        defaults.set(bookmark, forKey: "desktopWritableBookmark")
        let store = DesktopStore(defaults: defaults)
        await store.refresh()
        XCTAssertNil(store.errorMessage)
        return store
    }

    private func cleanUp() {
        defaults.removePersistentDomain(forName: suite)
        try? fm.removeItem(at: folder)
    }

    func testRenamePreservesFileAndFolderIdentityWithinNestedFolder() async throws {
        defer { cleanUp() }
        let store = try await fixture()
        let old = try XCTUnwrap(store.items.first)
        let renamed = await store.rename(old, to: "새 문서.txt")
        let file = try XCTUnwrap(renamed, "\(store.errorMessage ?? "No error") \(store.items.map(\.name))")
        XCTAssertEqual(file.fileIdentity, old.fileIdentity)
        XCTAssertEqual(try Data(contentsOf: file.url), Data([1]))
        XCTAssertFalse(fm.fileExists(atPath: old.url.path))
        let child = folder.appendingPathComponent("child", isDirectory: true)
        try fm.createDirectory(at: child, withIntermediateDirectories: false)
        try fm.copyItem(at: file.url, to: child.appendingPathComponent("inner"))
        await store.refresh()
        let directory = try XCTUnwrap(store.items.first(where: \.isDirectory))
        let moved = await store.rename(directory, to: "renamed")
        let target = try XCTUnwrap(moved)
        XCTAssertEqual(directory.fileIdentity, target.fileIdentity)
        let navigated = await store.navigate(.child(target))
        XCTAssertTrue(navigated)
        let inside = try XCTUnwrap(store.items.first)
        let changed = await store.rename(inside, to: "new")
        XCTAssertEqual(changed?.url.lastPathComponent, "new")
    }

    func testRenameRejectsCollisionsInvalidNamesReplacementsAndReadOnlyBookmarks() async throws {
        defer { cleanUp() }
        let store = try await fixture()
        let old = try XCTUnwrap(store.items.first)
        let other = folder.appendingPathComponent("second")
        try fm.createSymbolicLink(atPath: folder.appendingPathComponent("broken").path, withDestinationPath: "nowhere")
        for name in ["second", "broken", ".", "..", ".hidden", " ", "prefix/name", "name\0suffix"] {
            let result = await store.rename(old, to: name)
            XCTAssertNil(result, name)
            let expected: DesktopAccess.AccessError = ["second", "broken"].contains(name) ? .nameInUse : .invalidName
            XCTAssertEqual(store.errorMessage, expected.localizedDescription)
        }
        XCTAssertEqual(try Data(contentsOf: other), Data([2]))
        XCTAssertEqual(try Data(contentsOf: old.url), Data([1]))
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: folder.appendingPathComponent("broken").path), "nowhere")
        try fm.moveItem(at: old.url, to: folder.appendingPathComponent("saved"))
        try Data([3]).write(to: old.url)
        let changed = await store.rename(old, to: "wrong")
        XCTAssertNil(changed)
        XCTAssertEqual(store.errorMessage, DesktopAccess.AccessError.changedItem.localizedDescription)
        XCTAssertEqual(try Data(contentsOf: old.url), Data([3]))
        defaults.removeObject(forKey: "desktopWritableBookmark")
        let result = await store.rename(try XCTUnwrap(store.items.last), to: "wrong")
        XCTAssertNil(result)
        XCTAssertEqual(store.errorMessage, DesktopAccess.AccessError.reconnectForRename.localizedDescription)
        XCTAssertEqual(try Data(contentsOf: other), Data([2]))
    }

    func testCopyPublishesOneURLPerItemAndPathsAsPlainText() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        defer { cleanUp() }
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        let urls = ["a", "b.txt"].map { folder.appendingPathComponent($0) }
        for url in urls { try Data().write(to: url) }
        XCTAssertTrue(FileCommand.copy(urls, pathsOnly: false, to: board))
        XCTAssertEqual(board.readObjects(forClasses: [NSURL.self]) as? [URL], urls)
        XCTAssertTrue(FileCommand.copy(urls, pathsOnly: true, to: board))
        XCTAssertFalse(FileCommand.copy([], pathsOnly: true, to: board))
        XCTAssertEqual(board.string(forType: .string), urls.map(\.path).joined(separator: "\n"))
        XCTAssertNil(board.data(forType: .fileURL))
    }

    func testMonitorCoalescesEventsDefersBusyWorkAndStops() async throws {
        defer { cleanUp() }
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        let monitor = FolderMonitor()
        let ready = expectation(description: "visible folder updated after busy action")
        var attempts = 0
        monitor.watch(folder) {
            attempts += 1
            guard attempts > 1 else { return false }
            ready.fulfill()
            return true
        }
        for i in 1...12 { try Data().write(to: folder.appendingPathComponent(String(i))) }
        await fulfillment(of: [ready], timeout: 4)
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertEqual(attempts, 2)
        try Data().write(to: folder.appendingPathComponent("late"))
        monitor.stop()
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertEqual(attempts, 2)
    }

    func testMonitorSwitchesFolderAndSeesEditsWithoutReplacingTheFile() async throws {
        defer { cleanUp() }
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        let child = folder.appendingPathComponent("child", isDirectory: true)
        try fm.createDirectory(at: child, withIntermediateDirectories: false)
        let url = child.appendingPathComponent("test")
        try Data([1]).write(to: url)
        let monitor = FolderMonitor()
        defer { monitor.stop() }
        monitor.watch(folder) { XCTFail("Previous watch still active"); return true }
        let ready = expectation(description: "visible file was edited")
        monitor.watch(child) { ready.fulfill(); return true }
        let file = try FileHandle(forWritingTo: url)
        try file.write(contentsOf: Data([2, 3]))
        try file.close()
        await fulfillment(of: [ready], timeout: 4)
    }
}
