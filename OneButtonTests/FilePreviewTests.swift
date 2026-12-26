import XCTest
@testable import OneButton

@MainActor
final class FilePreviewTests: XCTestCase {
    func testReplacingASelectedFileBlocksPreviewAndThumbnail() async throws {
        let dir = try temporaryFolder()
        let url = dir.appendingPathComponent("Image.png")
        try Data([1]).write(to: url)
        let item = try XCTUnwrap(DesktopItem.contents(of: dir).first)
        let key = try XCTUnwrap(item.selectionKey)
        XCTAssertEqual(FilePreview.previewURL(for: item), url)
        try FileManager.default.moveItem(at: url, to: dir.appendingPathComponent("Old.png"))
        try Data([2]).write(to: url)
        XCTAssertNil(FilePreview.previewURL(for: item))
        let stamp = await ThumbnailLoader.cacheKey(for: key, pixels: 64)
        XCTAssertNil(stamp)
    }

    func testOnlyRegularImagesAndPDFsQualifyForThumbnails() async throws {
        let dir = try temporaryFolder()
        for name in ["Image.PNG", "Document.pdf", "Text.txt"] {
            try Data([1]).write(to: dir.appendingPathComponent(name))
        }
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("Folder.png"),
                                                withIntermediateDirectories: false)
        try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent("Link.png"),
                                                   withDestinationURL: dir.appendingPathComponent("Image.PNG"))
        var eligible: Set<String> = []
        for item in try DesktopItem.contents(of: dir) {
            let key = try XCTUnwrap(item.selectionKey)
            if await ThumbnailLoader.cacheKey(for: key, pixels: 64) != nil {
                eligible.insert(item.url.lastPathComponent)
            }
        }
        XCTAssertEqual(eligible, ["Image.PNG", "Document.pdf"])
    }

    func testThumbnailCacheTracksPixelSizeAndInPlaceChanges() async throws {
        let dir = try temporaryFolder()
        let url = dir.appendingPathComponent("Image.png")
        try Data([1]).write(to: url)
        let key = try XCTUnwrap(DesktopItem.contents(of: dir).first?.selectionKey)
        let small = await ThumbnailLoader.cacheKey(for: key, pixels: 48)
        let large = await ThumbnailLoader.cacheKey(for: key, pixels: 96)
        XCTAssertNotNil(small)
        XCTAssertNotEqual(large, small)
        try Data([1, 2]).write(to: url)
        let edited = await ThumbnailLoader.cacheKey(for: key, pixels: 48)
        XCTAssertNotNil(edited)
        XCTAssertNotEqual(small, edited)
    }

    private func temporaryFolder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: dir) }
        return dir
    }
}
