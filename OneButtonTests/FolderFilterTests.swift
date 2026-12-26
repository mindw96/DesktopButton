import XCTest
@testable import OneButton

@MainActor
final class FolderFilterTests: XCTestCase {
    private func isolatedDefaults() -> UserDefaults {
        let suite = "FolderFilterTests." + UUID().uuidString
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return UserDefaults(suiteName: suite)!
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        return folder
    }

    func testSearchAcceptsCanonicalKoreanAndHiddenExtensionWithoutReordering() {
        let url = URL(fileURLWithPath: "/test/Experiment.PDF")
        let first = DesktopItem(url: url, name: "실험 결과".decomposedStringWithCanonicalMapping, isDirectory: false)
        let second = DesktopItem(url: URL(fileURLWithPath: "/test/실험.png"), name: "실험.png", isDirectory: false)
        let all = [second, first]
        XCTAssertEqual(FolderFilter(query: " 실험 ").applying(to: all), all)
        XCTAssertEqual(FolderFilter(query: "결과").applying(to: all), [first])
        XCTAssertEqual(FolderFilter(query: "experiment.pdf").applying(to: all), [first])
        XCTAssertEqual(FolderFilter(query: ".PdF", kind: .pdf).applying(to: all), [first])
        XCTAssertEqual(FolderFilter(query: "실험", kind: .images).applying(to: all), [second])
        XCTAssertTrue(FolderFilter(query: "not found").applying(to: all).isEmpty)
        XCTAssertFalse(FolderFilter(query: "   ").isActive)
    }

    func testFileKindsRespectDirectoryFlagEvenWhenFolderHasExtension() {
        let names = ["a.PDF", "a.png", "b.HEIC", "b.png", "no-extension", "folder.png", "folder.pdf"]
        let files = names.map { name in
            DesktopItem(url: URL(fileURLWithPath: "/test/" + name), name: name,
                        isDirectory: name.hasPrefix("folder"))
        }
        XCTAssertEqual(FolderFilter(kind: .images).applying(to: files).map(\.name), ["a.png", "b.HEIC", "b.png"])
        XCTAssertEqual(FolderFilter(kind: .pdf).applying(to: files).map(\.name), ["a.PDF"])
        XCTAssertEqual(FolderFilter(kind: .folders).applying(to: files).map(\.name), ["folder.png", "folder.pdf"])
        XCTAssertEqual(FolderFilter().applying(to: files), files)
    }

    func testTodayUsesLocalMidnightAndExcludesNextMidnightOnShortDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let noon = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12)))
        let day = try XCTUnwrap(calendar.dateInterval(of: .day, for: noon))
        XCTAssertEqual(day.duration, 23 * 3600)
        let dates: [Date?] = [nil, day.start.addingTimeInterval(-1), day.start, day.end.addingTimeInterval(-1), day.end]
        let files = dates.enumerated().map { index, date in
            DesktopItem(url: URL(fileURLWithPath: "/test/\(index).png"), name: "\(index).png",
                        isDirectory: false, modifiedDate: date)
        }
        let filter = FolderFilter(kind: .images, modifiedToday: true)
        XCTAssertEqual(filter.applying(to: files, now: noon, calendar: calendar), [files[2], files[3]])
    }

    func testFilterEditsReuseSortedSnapshotAndOnlyTodayRequestsAdditionalDates() async throws {
        let folder = try temporaryFolder()
        for (name, size) in [("2.png", 3), ("10.png", 1), ("3.pdf", 2)] {
            try Data(repeating: 1, count: size).write(to: folder.appendingPathComponent(name))
        }
        let old = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: Date()))
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: folder.appendingPathComponent("2.png").path)
        var requests: [Bool] = []
        let store = DesktopStore(defaults: isolatedDefaults()) { sort, dates in
            requests.append(dates)
            return (folder, try DesktopItem.contents(of: folder, for: sort, includeModifiedDate: dates))
        }
        await store.refresh()
        XCTAssertEqual(store.totalItemCount, 3)
        XCTAssertTrue(store.items.allSatisfy { $0.modifiedDate == nil })
        await store.setFilter(FolderFilter(kind: .images))
        XCTAssertEqual(store.items.map(\.name), ["2.png", "10.png"])
        await store.setFilter(FolderFilter(query: "10", kind: .images))
        XCTAssertEqual(store.items.map(\.name), ["10.png"])
        store.sortDirection = .descending
        await store.setFilter(FolderFilter())
        XCTAssertEqual(store.items.map(\.name), ["10.png", "3.pdf", "2.png"])
        XCTAssertEqual(requests, [false])

        store.sortDirection = .ascending
        await store.setSortCriterion(.size)
        await store.setFilter(FolderFilter(kind: .images, modifiedToday: true))
        XCTAssertEqual(store.items.map(\.name), ["10.png"])
        XCTAssertEqual(store.items.first?.size, 1)
        XCTAssertNotNil(store.items.first?.modifiedDate)
        XCTAssertEqual(store.totalItemCount, 3)
        await store.setFilter(FolderFilter(modifiedToday: true))
        XCTAssertEqual(store.items.map(\.name), ["10.png", "3.pdf"])
        await store.setFilter(FolderFilter())
        XCTAssertEqual(store.items.map(\.name), ["10.png", "3.pdf", "2.png"])
        XCTAssertEqual(requests, [false, false, true])
    }

    func testHiddenSelectionCannotBeOpenedSharedOrTrashed() async throws {
        let folder = try temporaryFolder()
        let file = folder.appendingPathComponent("visible.pdf")
        let other = folder.appendingPathComponent("hidden.png")
        for url in [file, other] { try Data([42]).write(to: url) }
        let store = DesktopStore(defaults: isolatedDefaults()) { sort in
            (folder, try DesktopItem.contents(of: folder, for: sort))
        }
        await store.refresh()
        let both = store.items
        let hidden = try XCTUnwrap(both.first { $0.url == other })
        await store.setFilter(FolderFilter(kind: .pdf))
        XCTAssertEqual(store.dragURLs(for: store.items), [file])
        XCTAssertTrue(store.dragURLs(for: both).isEmpty)
        let opened = await store.open(hidden)
        XCTAssertFalse(opened)
        await store.moveToTrash(both)
        XCTAssertEqual(store.errorMessage, DesktopAccess.AccessError.changedItem.localizedDescription)
        for url in [file, other] { XCTAssertEqual(try Data(contentsOf: url), Data([42])) }
    }

    func testPendingDateFetchBlocksActionsAndCannotOverwriteNewerFilterOrFolder() async throws {
        let old = try temporaryFolder(), new = try temporaryFolder()
        try Data([1]).write(to: old.appendingPathComponent("old.png"))
        try Data([2]).write(to: new.appendingPathComponent("other.png"))
        try Data([3]).write(to: new.appendingPathComponent("notes.pdf"))
        let previous = try DesktopItem.contents(of: old)
        var pending: CheckedContinuation<DesktopSnapshot?, Error>?
        var requests: [Bool] = []
        let store = DesktopStore(defaults: isolatedDefaults()) { sort, dates in
            requests.append(dates)
            if requests.count == 1 { return (old, previous) }
            if requests.count == 2 {
                return try await withCheckedThrowingContinuation { pending = $0 }
            }
            return (new, try DesktopItem.contents(of: new, for: sort, includeModifiedDate: dates))
        }
        await store.refresh()
        XCTAssertEqual(store.dragURLs(for: previous).count, 1)
        var finished = false
        let lookup = Task {
            await store.setFilter(FolderFilter(modifiedToday: true))
            finished = true
        }
        while pending == nil && !finished { await Task.yield() }
        guard let pending else { return XCTFail("Today did not request missing modification dates") }
        XCTAssertTrue(store.isFilteringDates)
        XCTAssertTrue(store.dragURLs(for: previous).isEmpty)
        let opened = await store.open(previous[0])
        XCTAssertFalse(opened)
        await store.moveToTrash(previous)
        XCTAssertNil(store.errorMessage)
        await store.setFilter(FolderFilter(query: "old", modifiedToday: true))
        XCTAssertEqual(requests.count, 2)

        let shortcut = FolderFilter(kind: .pdf)
        await store.refresh(applying: shortcut)
        pending.resume(returning: (old, previous))
        await lookup.value
        XCTAssertEqual(requests, [false, true, false])
        XCTAssertEqual(store.folderURL, new)
        XCTAssertEqual(store.filter, shortcut)
        XCTAssertFalse(store.isFilteringDates)
        XCTAssertEqual(store.items.map(\.name), ["notes.pdf"])
        XCTAssertEqual(store.totalItemCount, 2)
    }

    func testCancellingTodayLookupLeavesVisibleFilesUsableAndAllowsRetry() async throws {
        let folder = try temporaryFolder()
        let file = folder.appendingPathComponent("report.pdf")
        try Data([1]).write(to: file)
        var interrupted = false
        let store = DesktopStore(defaults: isolatedDefaults()) { sort, dates in
            if dates && !interrupted {
                interrupted = true
                throw CancellationError()
            }
            return (folder, try DesktopItem.contents(of: folder, for: sort, includeModifiedDate: dates))
        }
        await store.refresh()
        let today = FolderFilter(modifiedToday: true)
        let session = MenuSession(store: store, photos: PhotoAttachments(directory: folder.appendingPathComponent(".photos")))
        session.apply(today)
        let deadline = Date().addingTimeInterval(5)
        while (!interrupted || session.filter.modifiedToday) && Date() < deadline {
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        XCTAssertTrue(interrupted)
        XCTAssertTrue(store.canUseItems)
        XCTAssertEqual(session.filter, store.filter)
        XCTAssertFalse(store.filter.modifiedToday)
        XCTAssertNil(store.errorMessage)
        XCTAssertEqual(store.items.map(\.url), [file])
        await store.setFilter(today)
        XCTAssertEqual(store.filter, today)
        XCTAssertFalse(store.isFilteringDates)
        XCTAssertNotNil(store.items.first?.modifiedDate)
    }

    func testFailedRefreshCannotRevealCachedResultsAfterFilterCleared() async throws {
        let folder = try temporaryFolder()
        try Data([1]).write(to: folder.appendingPathComponent("hidden.png"))
        var permitted = true
        let store = DesktopStore(defaults: isolatedDefaults()) { _ in
            guard permitted else { throw CocoaError(.fileReadNoPermission) }
            return (folder, try DesktopItem.contents(of: folder))
        }
        await store.refresh(applying: FolderFilter(kind: .pdf))
        XCTAssertEqual(store.totalItemCount, 1)
        XCTAssertTrue(store.items.isEmpty)
        permitted = false
        await store.refresh()
        await store.setFilter(FolderFilter())
        XCTAssertEqual(store.totalItemCount, 0)
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertNil(store.folderURL)
        XCTAssertNotNil(store.errorMessage)
    }
}
