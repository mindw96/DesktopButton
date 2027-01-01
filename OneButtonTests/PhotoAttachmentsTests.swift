import AppKit
import UniformTypeIdentifiers
import XCTest
@testable import OneButton

@MainActor
final class PhotoAttachmentsTests: XCTestCase {
    private let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=")!

    func testStagingPreservesNamesAndOriginalsAndIsolatesDuplicates() async throws {
        let (source, cache) = try makeFixture()
        let photos = PhotoAttachments(directory: cache)
        XCTAssertFalse(photos.isReady)
        XCTAssertEqual(photos.validatedURLs(), [])
        try await photos.addFixture(source)
        try await photos.addFixture(source)
        let urls = try XCTUnwrap(photos.validatedURLs())
        XCTAssertTrue(photos.isReady)
        XCTAssertEqual(Set(urls).count, 2)
        XCTAssertFalse(urls.contains(source))
        XCTAssertEqual(urls.map(\.lastPathComponent), [source.lastPathComponent, source.lastPathComponent])
        XCTAssertEqual(try urls.map { try Data(contentsOf: $0) }, [png, png])
        XCTAssertNotNil(photos.entries.first?.preview)

        photos.remove(photos.entries[0].id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: urls[0].path))
        XCTAssertEqual(photos.validatedURLs(), [urls[1]])
        photos.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: urls[1].path))
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testReplacedCopyInvalidatesWholeBatchAndDoesNotDeleteReplacement() async throws {
        let (source, cache) = try makeFixture()
        let photos = PhotoAttachments(directory: cache)
        try await photos.addFixture(source)
        try await photos.addFixture(source)
        let urls = try XCTUnwrap(photos.validatedURLs())
        let newData = Data("not the selected photo".utf8)
        try newData.write(to: urls[1], options: .atomic)
        XCTAssertNil(photos.validatedURLs())
        XCTAssertTrue(photos.entries[1].failed)
        XCTAssertFalse(photos.isReady)
        photos.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: urls[0].path))
        XCTAssertEqual(try Data(contentsOf: urls[1]), newData)
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testTruncatedCopyBlocksEntireBatchWithoutLosingIntactPhoto() async throws {
        let (source, cache) = try makeFixture()
        let photos = PhotoAttachments(directory: cache)
        try await photos.addFixture(source)
        try await photos.addFixture(source)
        let urls = try XCTUnwrap(photos.validatedURLs())
        let identity = try XCTUnwrap(FileIdentity(urls[1]))
        let handle = try FileHandle(forWritingTo: urls[1])
        try handle.truncate(atOffset: 0)
        try handle.close()
        XCTAssertEqual(FileIdentity(urls[1]), identity)

        XCTAssertNil(photos.validatedURLs())
        XCTAssertEqual(photos.entries.map(\.failed), [false, true])
        XCTAssertFalse(photos.isReady)
        XCTAssertFalse(FileManager.default.fileExists(atPath: urls[1].path))
        photos.remove(photos.entries[1].id)
        XCTAssertEqual(photos.validatedURLs(), [urls[0]])
        XCTAssertEqual(try Data(contentsOf: urls[0]), png)
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testSameSizeInPlaceEditInvalidatesCopy() async throws {
        let (source, cache) = try makeFixture()
        let photos = PhotoAttachments(directory: cache)
        try await photos.addFixture(source)
        let copy = try XCTUnwrap(photos.validatedURLs()?.first)
        let identity = try XCTUnwrap(FileIdentity(copy))
        let handle = try FileHandle(forWritingTo: copy)
        try handle.write(contentsOf: Data(repeating: 0, count: png.count))
        try handle.close()
        // Force a different timestamp even on filesystems with coarse time resolution.
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_600_000_000)],
                                              ofItemAtPath: copy.path)
        XCTAssertEqual(FileIdentity(copy), identity)
        XCTAssertEqual(try Data(contentsOf: copy).count, png.count)
        XCTAssertNil(photos.validatedURLs())
        XCTAssertTrue(photos.entries[0].failed)
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testOnlyExportedCopiesSurviveDiscardForDelayedReader() async throws {
        let (source, cache) = try makeFixture()
        let photos = PhotoAttachments(directory: cache, gracePeriod: 0.7)
        try await photos.addFixture(source)
        photos.markExported()
        try await photos.addFixture(source)
        let urls = try XCTUnwrap(photos.validatedURLs())
        photos.clear()
        XCTAssertEqual(try Data(contentsOf: urls[0]), png)
        XCTAssertFalse(FileManager.default.fileExists(atPath: urls[1].path))
        try await waitUntil { !FileManager.default.fileExists(atPath: urls[0].path) }
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testExportFromQuickLookKeepsOnlyTheDisplayedPhoto() async throws {
        let (source, cache) = try makeFixture()
        let photos = PhotoAttachments(directory: cache, gracePeriod: 0.7)
        try await photos.addFixture(source)
        try await photos.addFixture(source)
        let urls = try XCTUnwrap(photos.validatedURLs())
        photos.markExported(urls[1])
        photos.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: urls[0].path))
        XCTAssertEqual(try Data(contentsOf: urls[1]), png)
        try await waitUntil { !FileManager.default.fileExists(atPath: urls[1].path) }
    }

    func testNewSessionSkipsActiveCopiesAndReclaimsAbandonedOnes() async throws {
        let (source, cache) = try makeFixture()
        var original: PhotoAttachments? = PhotoAttachments(directory: cache)
        try await original?.addFixture(source)
        let copy = try XCTUnwrap(original?.validatedURLs()?.first)
        let unrelated = cache.appendingPathComponent("unrelated.png")
        try png.write(to: unrelated)
        do {
            let other = PhotoAttachments(directory: cache, gracePeriod: 0)
            XCTAssertTrue(other.entries.isEmpty)
            XCTAssertEqual(try Data(contentsOf: copy), png)
        }
        original = nil
        let recovered = PhotoAttachments(directory: cache, gracePeriod: 0)
        XCTAssertTrue(recovered.entries.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertEqual(try Data(contentsOf: unrelated), png)
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testMissingCacheRecreatesPrivateDirectoryAndKeepsNewLease() async throws {
        let (source, cache) = try makeFixture()
        let photos = PhotoAttachments(directory: cache)
        try FileManager.default.removeItem(at: cache)
        try await photos.addFixture(source)
        let copy = try XCTUnwrap(photos.validatedURLs()?.first)
        let attributes = try FileManager.default.attributesOfItem(atPath: cache.path)
        XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o700)
        let other = PhotoAttachments(directory: cache, gracePeriod: 0)
        XCTAssertTrue(other.entries.isEmpty)
        XCTAssertEqual(try Data(contentsOf: copy), png)
        photos.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testCacheSymlinkIsRejectedAndProviderRetryRecoversAfterRemoval() async throws {
        let (source, cache) = try makeFixture()
        let photos = PhotoAttachments(directory: cache)
        let target = source.deletingLastPathComponent().appendingPathComponent("other")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
        try FileManager.default.removeItem(at: cache)
        try FileManager.default.createSymbolicLink(at: cache, withDestinationURL: target)
        let provider = NSItemProvider()
        provider.registerFileRepresentation(forTypeIdentifier: UTType.png.identifier, fileOptions: [], visibility: .all) {
            completion in
            completion(source, false, nil)
            return nil
        }
        photos.addProviders([provider])
        try await waitUntil { !photos.entries[0].isLoading }
        XCTAssertTrue(photos.entries[0].failed)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: target.path).isEmpty)
        try FileManager.default.removeItem(at: cache)
        photos.retry(photos.entries[0].id)
        try await waitUntil { !photos.entries[0].isLoading }
        let copy = try XCTUnwrap(photos.validatedURLs()?.first)
        XCTAssertEqual(try Data(contentsOf: copy), png)
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testRecoveryNeverRemovesReplacedFileOrUnownedDirectory() async throws {
        let (source, cache) = try makeFixture()
        var photos: PhotoAttachments? = PhotoAttachments(directory: cache)
        try await photos?.addFixture(source)
        photos?.markExported()
        let copy = try XCTUnwrap(photos?.validatedURLs()?.first)
        photos = nil // Simulate quitting unexpectedly before delayed cleanup was scheduled.
        let replacement = Data("replacement".utf8)
        try replacement.write(to: copy, options: .atomic)
        let foreignFolder = cache.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: foreignFolder, withIntermediateDirectories: false)
        let foreign = foreignFolder.appendingPathComponent("user.png")
        try png.write(to: foreign)
        let recovered = PhotoAttachments(directory: cache, gracePeriod: 0)
        XCTAssertTrue(recovered.entries.isEmpty)
        XCTAssertEqual(try Data(contentsOf: copy), replacement)
        XCTAssertEqual(try Data(contentsOf: foreign), png)
    }

    func testRecoveryRemovesOnlyOwnedCopyAmongOtherFiles() async throws {
        let (source, cache) = try makeFixture()
        var photos: PhotoAttachments? = PhotoAttachments(directory: cache)
        try await photos?.addFixture(source)
        let copy = try XCTUnwrap(photos?.validatedURLs()?.first)
        let folder = copy.deletingLastPathComponent()
        let sidecar = folder.appendingPathComponent(".DS_Store")
        let other = folder.appendingPathComponent("other.png")
        let metadata = Data("metadata".utf8)
        try metadata.write(to: sidecar)
        try png.write(to: other)
        photos = nil

        let recovered = PhotoAttachments(directory: cache, gracePeriod: 0)
        XCTAssertTrue(recovered.entries.isEmpty)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(),
                       [sidecar.lastPathComponent, other.lastPathComponent].sorted())
        XCTAssertEqual(try Data(contentsOf: sidecar), metadata)
        XCTAssertEqual(try Data(contentsOf: other), png)
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testRecoverySkipsAmbiguousHardLinks() async throws {
        let (source, cache) = try makeFixture()
        var photos: PhotoAttachments? = PhotoAttachments(directory: cache)
        try await photos?.addFixture(source)
        let copy = try XCTUnwrap(photos?.validatedURLs()?.first)
        let link = copy.deletingLastPathComponent().appendingPathComponent("other.png")
        try FileManager.default.linkItem(at: copy, to: link)
        photos = nil

        let recovered = PhotoAttachments(directory: cache, gracePeriod: 0)
        XCTAssertTrue(recovered.entries.isEmpty)
        XCTAssertEqual(try Data(contentsOf: copy), png)
        XCTAssertEqual(try Data(contentsOf: link), png)
    }

    func testClearingDuringDownloadsCannotReinsertPhotos() async throws {
        let (source, cache) = try makeFixture()
        let photos = PhotoAttachments(directory: cache)
        let providers = (0..<5).map { _ in
            let provider = NSItemProvider()
            provider.registerFileRepresentation(forTypeIdentifier: UTType.png.identifier, fileOptions: [], visibility: .all) {
                completion in
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) {
                    completion(source, false, nil)
                }
                return nil
            }
            return provider
        }
        photos.addProviders(providers)
        XCTAssertTrue(photos.entries.allSatisfy(\.isLoading))
        photos.clear()
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertTrue(photos.entries.isEmpty)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: cache.path).isEmpty)
        XCTAssertEqual(try Data(contentsOf: source), png)
    }

    func testProviderFailureBlocksPartialExportAndRetryKeepsSelectionOrder() async throws {
        let (source, cache) = try makeFixture()
        let photos = PhotoAttachments(directory: cache)
        let unavailable = source.deletingLastPathComponent().appendingPathComponent("waiting.png")
        let first = NSItemProvider()
        first.suggestedName = "first"
        first.registerFileRepresentation(forTypeIdentifier: UTType.png.identifier, fileOptions: [], visibility: .all) {
            completion in
            if FileManager.default.fileExists(atPath: unavailable.path) {
                completion(unavailable, false, nil)
            } else {
                completion(nil, false, CocoaError(.fileReadNoSuchFile))
            }
            return nil
        }
        let second = NSItemProvider()
        second.suggestedName = "second.png"
        second.registerFileRepresentation(forTypeIdentifier: UTType.png.identifier, fileOptions: [], visibility: .all) {
            completion in
            completion(source, false, nil)
            return nil
        }
        photos.addProviders([first, second])
        XCTAssertNil(photos.validatedURLs())
        try await waitUntil { !photos.entries.contains(where: \.isLoading) }
        XCTAssertEqual(photos.entries.map(\.failed), [true, false])
        XCTAssertNil(photos.validatedURLs())

        try png.write(to: unavailable)
        photos.retry(photos.entries[0].id)
        try await waitUntil { !photos.entries.contains(where: \.isLoading) }
        let urls = try XCTUnwrap(photos.validatedURLs())
        XCTAssertEqual(urls.map(\.lastPathComponent), ["first.png", "second.png"])
        XCTAssertEqual(try urls.map { try Data(contentsOf: $0) }, [png, png])
        photos.clear()
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTFail("Timed out waiting for photo attachment state")
    }

    private func makeFixture() throws -> (URL, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("사진 첨부.png")
        try png.write(to: source)
        return (source, folder.appendingPathComponent("cache", isDirectory: true))
    }
}
