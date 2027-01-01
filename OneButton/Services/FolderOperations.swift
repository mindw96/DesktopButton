import Darwin
import Foundation

enum FolderOperation: Sendable {
    case createFolder(String), importItems(ClipboardFiles), duplicate, compress, copy, move

    enum Problem: LocalizedError {
        case recursive, crossVolume, unsupported, zipLimit

        var errorDescription: String? {
            switch self {
            case .recursive: return String(localized: "Choose a destination outside the selected folders.")
            case .crossVolume: return String(localized: "To move files to another volume, copy them first.")
            case .zipLimit: return String(localized: "This selection exceeds the ZIP size or item limit.")
            case .unsupported:
                return String(localized: "Only downloaded files and folders without symbolic links can be copied or compressed.")
            }
        }
    }

    private typealias AccessError = DesktopAccess.AccessError

    private static func failure(_ code: Int32 = errno) -> Error {
        if code == EEXIST { return AccessError.nameInUse }
        if code == EXDEV { return Problem.crossVolume }
        return POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
    }

    private static func metadata(_ fd: Int32, _ name: String = ".") throws -> stat {
        var info = stat()
        guard fstatat(fd, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { throw failure() }
        return info
    }

    // Publish with no-overwrite semantics even when another process creates the same name concurrently.
    static func publish(_ temporary: String, from source: Int32, identity: FileIdentity,
                        as name: String, into destination: Int32, folder: URL, autoNumber: Bool = true,
                        validate: () throws -> Void) throws -> FileSelectionKey {
        var target = name
        var number = 1
        while true {
            try validate()
            let info = try metadata(source, temporary)
            guard FileIdentity(info) == identity else { throw AccessError.changedItem }
            let isFolder = info.st_mode & S_IFMT == S_IFDIR
            if renameatx_np(source, temporary, destination, target, UInt32(RENAME_EXCL)) == 0 {
                return FileSelectionKey(url: folder.appendingPathComponent(target, isDirectory: isFolder), identity: identity)
            }
            guard errno == EEXIST, autoNumber else { throw failure() }
            let ext = (name as NSString).pathExtension
            let stem = ext.isEmpty ? name : (name as NSString).deletingPathExtension
            number += 1
            target = "\(stem) \(number)" + (ext.isEmpty ? "" : "." + ext)
        }
    }

    @concurrent
    func run(_ files: [DesktopItem], from source: URL, to folder: URL,
             validate: @Sendable () throws -> Void) async throws -> [FileSelectionKey] {
        try validate()
        if case .importItems(let contents) = self {
            return try await contents.save(in: folder, validate: validate)
        }
        let dest = open(folder.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
        guard dest >= 0 else { throw Self.failure() }
        defer { close(dest) }
        let targetInfo = try Self.metadata(dest)
        let targetID = FileIdentity(targetInfo)
        func checkTarget() throws {
            try Task.checkCancellation()
            try validate()
            guard FileIdentity(folder) == targetID else { throw AccessError.changedFolder }
        }
        if case .createFolder(let name) = self {
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !name.hasPrefix("."),
                  !name.contains("/"), !name.utf8.contains(0) else { throw AccessError.invalidName }
            try checkTarget()
            guard mkdirat(dest, name, 0o755) == 0 else { throw Self.failure() }
            let key = FileSelectionKey(url: folder.appendingPathComponent(name, isDirectory: true),
                                       identity: FileIdentity(try Self.metadata(dest, name)))
            return [key]
        }

        let input = open(source.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
        guard input >= 0 else { throw Self.failure() }
        defer { close(input) }
        let sourceID = FileIdentity(try Self.metadata(input))
        func checkRoots() throws {
            try checkTarget()
            guard FileIdentity(source) == sourceID else { throw AccessError.changedFolder }
        }
        try checkRoots()
        guard !files.isEmpty, Set(files.map(\.url)).count == files.count else { throw AccessError.changedItem }
        let moving: Bool
        if case .move = self { moving = true } else { moving = false }
        let keys = try files.map { file -> FileSelectionKey in
            guard file.isChild(of: source), let key = file.selectionKey, !file.url.path.utf8.contains(0) else {
                throw AccessError.changedItem
            }
            let name = key.url.lastPathComponent
            let info = try Self.metadata(input, name)
            guard FileIdentity(info) == key.identity else { throw AccessError.changedItem }
            guard info.st_mode & S_IFMT == S_IFREG || info.st_mode & S_IFMT == S_IFDIR else { throw Problem.unsupported }
            if info.st_mode & S_IFMT == S_IFDIR, targetID == key.identity ||
                folder.standardizedFileURL.pathComponents.starts(with: key.url.standardizedFileURL.pathComponents) {
                throw Problem.recursive
            }
            if moving {
                guard info.st_dev == targetInfo.st_dev else { throw Problem.crossVolume }
                var existing = stat()
                guard fstatat(dest, name, &existing, AT_SYMLINK_NOFOLLOW) != 0 else { throw AccessError.nameInUse }
                guard errno == ENOENT else { throw Self.failure() }
            }
            return key
        }
        if moving {
            return try keys.map { key in
                let name = key.url.lastPathComponent
                return try Self.publish(name, from: input, identity: key.identity, as: name, into: dest,
                                        folder: folder, autoNumber: false, validate: checkRoots)
            }
        }

        // Finish copying every selected item before publishing any of them.
        let temporary = ".fib-" + UUID().uuidString
        guard mkdirat(dest, temporary, 0o700) == 0 else { throw Self.failure() }
        let stage = openat(dest, temporary, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
        guard stage >= 0 else { throw Self.failure() }
        defer { close(stage) }
        let stageID = FileIdentity(try Self.metadata(stage))
        defer {
            if let info = try? Self.metadata(dest, temporary), FileIdentity(info) == stageID {
                removefileat(dest, temporary, nil, UInt32(REMOVEFILE_RECURSIVE))
            }
        }
        let archive: ZIPArchive?
        let names: [String]
        if case .compress = self {
            let name = (keys.count == 1 ? keys[0].url.lastPathComponent : String(localized: "Archive")) + ".zip"
            archive = try ZIPArchive(Self.newFile(in: stage, name: name))
            names = [name]
        } else {
            archive = nil
            names = keys.map { $0.url.lastPathComponent }
        }
        for key in keys {
            try checkRoots()
            try Self.copyEntry(key.url.lastPathComponent, from: input, expected: key.identity, to: stage,
                               excluding: targetID, archive: archive, prefix: "")
        }
        try archive?.finish()
        try checkRoots()
        for key in keys where FileIdentity(key.url) != key.identity { throw AccessError.changedItem }
        return try names.map { name in
            let identity = FileIdentity(try Self.metadata(stage, name))
            return try Self.publish(name, from: stage, identity: identity, as: name,
                                    into: dest, folder: folder, validate: checkRoots)
        }
    }

    private static func newFile(in folder: Int32, name: String) throws -> FileHandle {
        let fd = openat(folder, name, O_CREAT | O_EXCL | O_CLOEXEC | O_WRONLY | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw failure() }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    private static func copyEntry(_ name: String, from parent: Int32, expected: FileIdentity?, to destination: Int32,
                                  excluding target: FileIdentity, archive: ZIPArchive?, prefix: String) throws {
        try Task.checkCancellation()
        let info = try metadata(parent, name)
        let identity = FileIdentity(info)
        guard expected == nil || expected == identity else { throw AccessError.changedItem }
        guard identity != target else { throw Problem.recursive }
        let directory = info.st_mode & S_IFMT == S_IFDIR
        guard directory || info.st_mode & S_IFMT == S_IFREG,
              info.st_flags & UInt32(SF_DATALESS) == 0 else { throw Problem.unsupported }
        let fd = openat(parent, name, O_RDONLY | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW)
        guard fd >= 0 else { throw failure() }
        defer { close(fd) }
        var current = stat()
        guard fstat(fd, &current) == 0, FileIdentity(current) == identity else { throw AccessError.changedItem }
        if let archive {
            try archive.add(prefix + name, source: FileHandle(fileDescriptor: fd, closeOnDealloc: false), info: current)
        } else if !directory {
            let file = try newFile(in: destination, name: name)
            guard fcopyfile(fd, file.fileDescriptor, nil, copyfile_flags_t(COPYFILE_DATA | COPYFILE_XATTR)) == 0,
                  fchmod(file.fileDescriptor, info.st_mode & 0o777) == 0 else { throw failure() }
            try file.close()
        }
        if directory {
            var output = destination
            if archive == nil {
                guard mkdirat(destination, name, 0o700) == 0 else { throw failure() }
                output = openat(destination, name, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
                guard output >= 0 else { throw failure() }
            }
            defer { if archive == nil { close(output) } }
            let duplicate = dup(fd)
            guard duplicate >= 0 else { throw failure() }
            guard let entries = fdopendir(duplicate) else {
                let error = failure()
                close(duplicate)
                throw error
            }
            defer { closedir(entries) }
            while true {
                errno = 0
                guard let entry = readdir(entries) else {
                    guard errno == 0 else { throw failure() }
                    break
                }
                guard let child = withUnsafeBytes(of: entry.pointee.d_name, { bytes in
                    String(validatingUTF8: bytes.bindMemory(to: CChar.self).baseAddress!)
                }) else { throw CocoaError(.fileReadInvalidFileName) }
                if child == "." || child == ".." { continue }
                try copyEntry(child, from: fd, expected: nil, to: output, excluding: target,
                              archive: archive, prefix: prefix + name + "/")
            }
        }
        guard fstat(fd, &current) == 0, current.st_size == info.st_size,
              current.st_mtimespec.tv_sec == info.st_mtimespec.tv_sec,
              current.st_mtimespec.tv_nsec == info.st_mtimespec.tv_nsec,
              FileIdentity(try metadata(parent, name)) == identity else { throw AccessError.changedItem }
    }
}
