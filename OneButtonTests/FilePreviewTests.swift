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

    func testOnlyRegularSupportedFilesQualifyForThumbnails() async throws {
        let dir = try temporaryFolder()
        let supported = ["Image.PNG", "Document.pdf", "Clip.mp4", "Movie.MOV", "Sales.pages", "Pages.docx",
                         "Notes.key", "Data.numbers", "Slides.pptx", "Sheet.xlsx", "Letter.odt"]
        for name in supported + ["Text.txt", "Archive.zip"] {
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
        XCTAssertEqual(eligible, Set(supported))
    }

    func testPreviewSummarizesLocalImageAndRejectsSymlinksAndReplacements() async throws {
        let dir = try temporaryFolder()
        let source = dir.appendingPathComponent("preview.png")
        let png = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII="))
        try png.write(to: source)
        let link = dir.appendingPathComponent("link.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
        let items = try DesktopItem.contents(of: dir)
        let item = try XCTUnwrap(items.first { $0.url == source })
        let shortcut = try XCTUnwrap(items.first { $0.url == link })
        let summary = await FilePreview.summary(for: item)
        XCTAssertTrue(summary.contains(ByteCountFormatter.string(fromByteCount: Int64(png.count), countStyle: .file)))
        XCTAssertTrue(summary.contains("1 × 1 px"))
        XCTAssertNil(FilePreview.previewURL(for: shortcut))
        let linkSummary = await FilePreview.summary(for: shortcut)
        XCTAssertEqual(linkSummary, "")
        try png.write(to: source, options: .atomic)
        let replaced = await FilePreview.summary(for: item)
        XCTAssertEqual(replaced, "")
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
