import AppKit
import Combine
import ImageIO
import os
import PhotosUI
import UniformTypeIdentifiers

/// An in-memory selection. Only items explicitly returned by the system picker are requested.
@MainActor
final class PhotoAttachments: ObservableObject {
    struct Entry: Identifiable {
        let id = UUID()
        fileprivate let provider: NSItemProvider
        fileprivate var pickerResult: PHPickerResult?
        fileprivate var file: PhotoCopy?
        fileprivate(set) var preview: NSImage?
        fileprivate(set) var failed = false

        var name: String { file?.url.lastPathComponent ?? provider.suggestedName ?? String(localized: "Photo") }
        var previewItem: DesktopItem? {
            guard let file else { return nil }
            return DesktopItem(url: file.url, name: name, isDirectory: false, fileIdentity: file.identity)
        }
        var isLoading: Bool { file == nil && !failed }
    }

    @Published private(set) var entries: [Entry] = []
    var isReady: Bool { !entries.isEmpty && entries.allSatisfy { $0.file != nil } }

    // Cap downloads and concurrent disk copies, preserving the original picker order.
    private var downloads: [UUID: Progress] = [:]
    private var exportDeadlines: [UUID: Date] = [:]
    private let cache: PhotoCopy.Cache
    private let gracePeriod: TimeInterval

    init(directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("FolderInBarPhotos", isDirectory: true),
         gracePeriod: TimeInterval = 3600) {
        cache = PhotoCopy.Cache(directory: directory, gracePeriod: gracePeriod)
        self.gracePeriod = gracePeriod
    }

    func add(_ items: [PHPickerResult]) {
        entries.append(contentsOf: items.map { Entry(provider: $0.itemProvider, pickerResult: $0) })
        startDownloads()
    }

    func retry(_ id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id && $0.failed }) else { return }
        entries[index].failed = false
        startDownloads()
    }

    func remove(_ id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        discard(entries.remove(at: index))
        downloads.removeValue(forKey: id)?.cancel()
        startDownloads()
    }

    func clear() {
        downloads.values.forEach { $0.cancel() }
        downloads.removeAll()
        entries.forEach(discard)
        entries.removeAll()
    }

    private func discard(_ entry: Entry) {
        entry.file?.discard(after: exportDeadlines.removeValue(forKey: entry.id))
    }

    /// Validate the entire batch immediately before publishing any URLs.
    func validatedURLs() -> [URL]? {
        var urls = [URL]()
        for i in entries.indices {
            guard let file = entries[i].file else { return nil }
            guard file.isReadable else {
                discard(entries[i])
                entries[i].file = nil
                entries[i].failed = true
                return nil
            }
            urls.append(file.url)
        }
        return urls
    }

    func markExported(_ url: URL? = nil) {
        let deadline = Date().addingTimeInterval(gracePeriod)
        for entry in entries where entry.file != nil && (url == nil || entry.file?.url == url) {
            exportDeadlines[entry.id] = deadline
            entry.file?.refreshLease()
        }
    }

    private func startDownloads() {
        for index in entries.indices {
            guard downloads.count < 3 else { break }
            let entry = entries[index]
            let id = entry.id
            guard entry.isLoading, downloads[id] == nil else { continue }
            let provider = entry.provider
            guard let type = provider.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: .image) == true }) else {
                entries[index].failed = true
                continue
            }
            #if !LEGACY_PHOTOS_SDK
            if #available(macOS 27.3, *), let result = entry.pickerResult, entry.preview == nil {
                result.requestThumbnailImageURL(preferredSize: .small) { [weak self] response in
                    // The thumbnail URL expires as soon as this handler returns.
                    guard let url = try? response.get(), let data = try? Data(contentsOf: url) else { return }
                    Task { @MainActor in
                        guard let self, let i = self.entries.firstIndex(where: { $0.id == id && $0.isLoading }) else { return }
                        self.entries[i].preview = NSImage(data: data)
                    }
                }
            }
            #endif
            let name = provider.suggestedName
            downloads[id] = provider.loadFileRepresentation(forTypeIdentifier: type) { [weak self, cache] url, error in
                // The provider's temporary file must also be copied inside its callback.
                let file = error == nil ? url.flatMap { try? PhotoCopy(copying: $0, name: name, to: cache) } : nil
                Task { @MainActor in
                    guard let self, let i = self.entries.firstIndex(where: { $0.id == id }) else {
                        file?.discard()
                        return
                    }
                    self.downloads[id] = nil
                    self.entries[i].file = file
                    self.entries[i].failed = file == nil
                    if self.entries[i].preview == nil {
                        self.entries[i].preview = file?.thumbnail.map { NSImage(cgImage: $0, size: .zero) }
                    }
                    self.startDownloads()
                }
            }
        }
    }

    #if DEBUG
    func addProviders(_ providers: [NSItemProvider]) {
        entries.append(contentsOf: providers.map { Entry(provider: $0) })
        startDownloads()
    }

    func addFixture(_ url: URL) async throws {
        let file = try await Task.detached { [cache] in try PhotoCopy(copying: url, name: nil, to: cache) }.value
        entries.append(Entry(provider: NSItemProvider(contentsOf: url) ?? NSItemProvider(), file: file,
                             preview: file.thumbnail.map { NSImage(cgImage: $0, size: .zero) }))
    }
    #endif
}

private struct PhotoCopy: Sendable {
    // An in-place write keeps the inode. Check the staged bytes' metadata without
    // reading every full-resolution image again on the main thread at drag time.
    private struct ContentStamp: Equatable, Sendable {
        let size: off_t
        let modifiedSeconds: time_t
        let modifiedNanoseconds: Int

        init?(_ url: URL) {
            var info = stat()
            guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
                  info.st_size > 0 else { return nil }
            size = info.st_size
            modifiedSeconds = info.st_mtimespec.tv_sec
            modifiedNanoseconds = info.st_mtimespec.tv_nsec
        }
    }

    let url: URL
    let thumbnail: CGImage?
    let identity: FileIdentity
    private let parentIdentity: FileIdentity
    private let contentStamp: ContentStamp
    private let marker: URL

    private var parent: URL { url.deletingLastPathComponent() }
    private var unchanged: Bool { FileIdentity(parent) == parentIdentity && FileIdentity(url) == identity }
    var isReadable: Bool {
        unchanged && ContentStamp(url) == contentStamp && FileManager.default.isReadableFile(atPath: url.path)
    }

    init(copying source: URL, name: String?, to cache: Cache) throws {
        let fm = FileManager.default
        guard source.isFileURL, try source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
              let image = CGImageSourceCreateWithURL(source as CFURL, nil), CGImageSourceGetCount(image) > 0,
              let identifier = CGImageSourceGetType(image), let type = UTType(identifier as String), type.conforms(to: .image)
        else { throw CocoaError(.fileReadCorruptFile) }

        let root = try cache.prepare()
        let directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let filename = Self.filename(for: source, suggested: name, type: type)
        let copy = directory.appendingPathComponent(filename, isDirectory: false)
        do {
            try fm.copyItem(at: source, to: copy)
            guard let parentIdentity = FileIdentity(directory), let identity = FileIdentity(copy),
                  let contentStamp = ContentStamp(copy),
                  let marker = Self.ownershipMarker(for: copy) else {
                throw CocoaError(.fileReadUnknown)
            }
            try Data().write(to: marker, options: .withoutOverwriting)
            self.marker = marker
            self.url = copy
            self.parentIdentity = parentIdentity
            self.identity = identity
            self.contentStamp = contentStamp
            self.thumbnail = CGImageSourceCreateThumbnailAtIndex(image, 0, [
                kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 128
            ] as CFDictionary)
        } catch {
            _ = unlink(copy.path)
            _ = rmdir(directory.path)
            throw error
        }
    }

    private static func filename(for source: URL, suggested: String?, type: UTType) -> String {
        let name = (suggested as NSString?)?.lastPathComponent ?? source.lastPathComponent
        let safe = name.isEmpty || name.hasPrefix(".") ? "Photo" : name
        let ext = (safe as NSString).pathExtension
        if !ext.isEmpty, UTType(filenameExtension: ext) == type { return safe }
        let stem = ext.isEmpty ? safe : (safe as NSString).deletingPathExtension
        let suffix = UTType(filenameExtension: source.pathExtension) == type ? source.pathExtension : type.preferredFilenameExtension
        return suffix.map { stem + "." + $0 } ?? safe
    }

    // Bind a private cache directory to the exact file we created, even across restarts.
    // A UUID-shaped folder alone isn't evidence that its current contents belong to us.
    private static func ownershipMarker(for url: URL) -> URL? {
        let directory = url.deletingLastPathComponent()
        var file = stat()
        var folder = stat()
        // Multiple hard links make it impossible to identify the original name on recovery.
        guard lstat(url.path, &file) == 0, file.st_mode & S_IFMT == S_IFREG, file.st_nlink == 1,
              lstat(directory.path, &folder) == 0, folder.st_mode & S_IFMT == S_IFDIR else { return nil }
        return directory.appendingPathComponent(".fib-\(folder.st_ino)-\(file.st_ino)")
    }

    func refreshLease() {
        // Refresh the grace period for a second export, including across an app restart.
        if unchanged {
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: parent.path)
        }
    }

    func discard(after deadline: Date? = nil) {
        // Capture only the lease, never a full-size photo or the picker result.
        Self.remove(url, marker: marker, identity: identity, parentIdentity: parentIdentity, after: deadline)
    }

    private static func remove(_ url: URL, marker: URL, identity: FileIdentity, parentIdentity: FileIdentity, after date: Date?) {
        var info = stat()
        guard lstat(marker.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size == 0,
              let markerID = FileIdentity(marker) else { return }
        let clean: @Sendable () -> Void = {
            let parent = url.deletingLastPathComponent()
            guard FileIdentity(parent) == parentIdentity, FileIdentity(marker) == markerID else { return }
            if FileIdentity(url) == identity { _ = unlink(url.path) }
            _ = unlink(marker.path)
            _ = rmdir(parent.path) // Never remove other entries recursively.
        }
        if let date, date.timeIntervalSinceNow > 0 {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + date.timeIntervalSinceNow) { clean() }
        } else {
            clean()
        }
    }

    struct Cache: Sendable {
        private let root: URL
        private let lease: OSAllocatedUnfairLock<FileHandle?>

        init(directory: URL, gracePeriod: TimeInterval) {
            root = directory
            lease = OSAllocatedUnfairLock(initialState: PhotoCopy.openCache(in: directory, gracePeriod: gracePeriod))
        }

        // Picker callbacks can overlap, and a purged directory leaves a lock on the old inode.
        func prepare() throws -> URL {
            try lease.withLock { handle in
                var current = stat()
                var opened = stat()
                if let handle, fstat(handle.fileDescriptor, &opened) == 0, lstat(root.path, &current) == 0,
                   current.st_dev == opened.st_dev, current.st_ino == opened.st_ino { return root }
                guard let renewed = PhotoCopy.openCache(in: root) else { throw CocoaError(.fileWriteNoPermission) }
                handle = renewed
                return root
            }
        }
    }

    /// A second running instance must never reap an older instance's active copies.
    /// An advisory lock is released by the OS even if the app crashes.
    private static func openCache(in root: URL, gracePeriod: TimeInterval? = nil) -> FileHandle? {
        let fm = FileManager.default
        try? fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let fd = open(root.path, O_DIRECTORY | O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        let lease = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        if let gracePeriod, flock(fd, LOCK_EX | LOCK_NB) == 0 {
            reclaimAbandonedCopies(in: root, gracePeriod: gracePeriod)
        }
        return flock(fd, LOCK_SH | LOCK_NB) == 0 ? lease : nil
    }

    private static func reclaimAbandonedCopies(in root: URL, gracePeriod: TimeInterval) {
        let fm = FileManager.default
        guard let folders = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return }
        for folder in folders where UUID(uuidString: folder.lastPathComponent) != nil {
            guard let attributes = try? fm.attributesOfItem(atPath: folder.path),
                  attributes[.type] as? FileAttributeType == .typeDirectory,
                  let modified = attributes[.modificationDate] as? Date,
                  let parentIdentity = FileIdentity(folder),
                  let files = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { continue }
            // Finder metadata and unrelated files can coexist with a recoverable copy.
            // Only remove files with their own matching ownership marker.
            for file in files where !file.lastPathComponent.hasPrefix(".") {
                guard let identity = FileIdentity(file), let marker = ownershipMarker(for: file) else { continue }
                remove(file, marker: marker, identity: identity, parentIdentity: parentIdentity,
                       after: modified.addingTimeInterval(gracePeriod))
            }
        }
    }
}
