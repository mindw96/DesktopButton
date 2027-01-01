import AppKit
import Darwin
import ImageIO
import UniformTypeIdentifiers

enum ClipboardFiles: Sendable {
    case files([URL])
    case image(Data)

    enum Problem: LocalizedError {
        case empty, readOnly, unsupported, invalidImage, changed

        var errorDescription: String? {
            switch self {
            case .empty: return String(localized: "Paste files or an image copied to the clipboard.")
            case .readOnly: return String(localized: "Reconnect this folder once to allow pasting files.")
            case .unsupported: return String(localized: "Only downloaded regular files can be pasted.")
            case .invalidImage: return String(localized: "Could not read this image.")
            case .changed: return String(localized: "The clipboard changed. Try again.")
            }
        }
    }

    // Read only on Paste or Drop. Finder may also advertise a preview of its files.
    @MainActor
    static func read(_ board: NSPasteboard) throws -> Self {
        let revision = board.changeCount
        guard let entries = board.pasteboardItems, !entries.isEmpty else { throw Problem.empty }
        if entries.contains(where: { $0.types.contains(.fileURL) }) {
            guard let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
                  urls.count == entries.count else { throw Problem.unsupported }
            guard revision == board.changeCount else { throw Problem.changed }
            return .files(urls)
        }
        guard entries.count == 1,
              let type = board.availableType(from: [.png, .tiff, .init(UTType.jpeg.identifier)]),
              let data = board.data(forType: type) else { throw Problem.empty }
        guard revision == board.changeCount else { throw Problem.changed }
        return .image(data)
    }

    static func canCopyImage(_ item: DesktopItem) -> Bool {
        !item.isDirectory && UTType(filenameExtension: item.url.pathExtension)?.conforms(to: .image) == true
    }

    @concurrent
    static func imageContents(_ item: DesktopItem) async throws -> Data {
        guard canCopyImage(item), let identity = item.fileIdentity else { throw Problem.invalidImage }
        let input = try openSource(item.url, expected: identity)
        defer { try? input.close() }
        guard let data = try input.readToEnd() else { throw Problem.invalidImage }
        return try png(data)
    }

    private static func png(_ data: Data) throws -> Data {
        let result = NSMutableData()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source), UTType(type as String)?.conforms(to: .image) == true,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: max(width, height)
              ] as CFDictionary),
              let destination = CGImageDestinationCreateWithData(result, UTType.png.identifier as CFString, 1, nil)
        else { throw Problem.invalidImage }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw Problem.invalidImage }
        return result as Data
    }

    private static func openSource(_ url: URL, expected: FileIdentity? = nil) throws -> FileHandle {
        var before = stat()
        guard url.isFileURL, !url.path.utf8.contains(0),
              lstat(url.path, &before) == 0, before.st_mode & S_IFMT == S_IFREG,
              before.st_flags & UInt32(SF_DATALESS) == 0 else { throw Problem.unsupported }
        let fd = Darwin.open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw systemError() }
        let source = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, FileIdentity(info) == FileIdentity(before),
              expected == nil || FileIdentity(info) == expected else { throw DesktopAccess.AccessError.changedItem }
        return source
    }

    private static func systemError(_ code: Int32 = errno) -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
    }

    @discardableResult
    @concurrent
    func save(in folder: URL, validate: @Sendable () throws -> Void) async throws -> [FileSelectionKey] {
        let directory = Darwin.open(folder.path, O_DIRECTORY | O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard directory >= 0 else { throw Self.systemError() }
        defer { close(directory) }
        var opened = stat()
        guard fstat(directory, &opened) == 0 else { throw Self.systemError() }
        func checkFolder() throws {
            try Task.checkCancellation()
            try validate()
            guard FileIdentity(folder) == FileIdentity(opened) else { throw DesktopAccess.AccessError.changedFolder }
        }

        // Stage the whole batch in the open directory. An unreadable later file must not
        // leave earlier files half-pasted or cause cleanup to follow a replaced directory.
        var staged: [(temporary: String, identity: FileIdentity, name: String)] = []
        func owns(_ name: String, _ identity: FileIdentity) -> Bool {
            var info = stat()
            return fstatat(directory, name, &info, AT_SYMLINK_NOFOLLOW) == 0 && FileIdentity(info) == identity
        }
        defer {
            for entry in staged where owns(entry.temporary, entry.identity) {
                unlinkat(directory, entry.temporary, 0)
            }
        }
        func stage(_ name: String, write: (FileHandle) throws -> Void) throws {
            guard !["", ".", ".."].contains(name), !name.contains("/"), !name.utf8.contains(0)
            else { throw DesktopAccess.AccessError.invalidName }
            try checkFolder()
            let temporary = ".fib-" + UUID().uuidString
            let fd = openat(directory, temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
            guard fd >= 0 else { throw Self.systemError() }
            let output = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            var info = stat()
            guard fstat(fd, &info) == 0 else { throw Self.systemError() }
            staged.append((temporary, FileIdentity(info), name))
            try write(output)
            try output.close()
        }
        switch self {
        case .files(let urls):
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let input = try Self.openSource(url)
                defer { try? input.close() }
                try stage(url.lastPathComponent) { output in
                    guard fcopyfile(input.fileDescriptor, output.fileDescriptor, nil, copyfile_flags_t(COPYFILE_DATA | COPYFILE_XATTR)) == 0
                    else { throw Self.systemError() }
                }
            }
        case .image(let data):
            let png = try Self.png(data)
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
            let name = String(localized: "Clipboard Image") + " " + formatter.string(from: Date()) + ".png"
            try stage(name) { try $0.write(contentsOf: png) }
        }
        return try staged.map { entry in
            try FolderOperation.publish(entry.temporary, from: directory, identity: entry.identity,
                                        as: entry.name, into: directory, folder: folder, validate: checkFolder)
        }
    }
}
