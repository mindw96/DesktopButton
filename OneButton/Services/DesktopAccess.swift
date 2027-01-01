import AppKit

struct FavoriteFolder: Identifiable, Equatable, Codable {
    let id: String
    let name: String
    let path: String
    let bookmark: Data
}

struct FolderStep: Hashable, Sendable, Codable {
    let name: String
    let identity: FileIdentity
    var isHidden = false
}

@MainActor
final class DesktopAccess {
    private static let bookmarkKey = "desktopBookmark"
    private static let writableBookmarkKey = "desktopWritableBookmark"
    private static let folderIdentityKey = "desktopFolderIdentity"
    private static let favoritesKey = "favoriteFolders"
    private let defaults: UserDefaults
    private let favoriteID: String?
    private var temporaryBookmark: Data?
    private var active: (url: URL, bookmark: Data, identity: String)?

    var connectedFolderIdentity: String? { active?.identity }
    var hasBookmark: Bool { bookmark != nil }
    var primaryIdentity: String? { primaryRecord?["identity"] as? String }
    var primaryName: String? { primaryRecord?["name"] as? String }
    var favorites: [FavoriteFolder] { (try? readFavorites()) ?? [] }

    private var primaryRecord: [String: Any]? {
        guard let data = defaults.data(forKey: Self.bookmarkKey),
              let record = defaults.dictionary(forKey: Self.folderIdentityKey),
              record["bookmark"] as? Data == data else { return nil }
        return record
    }

    private var bookmark: Data? {
        if let temporaryBookmark { return temporaryBookmark }
        if let favoriteID { return favorites.first { $0.id == favoriteID }?.bookmark }
        return defaults.data(forKey: Self.bookmarkKey)
    }

    private var hasWritableBookmark: Bool {
        if favoriteID != nil { return hasBookmark }
        // Another installed version can replace the shared bookmark with a read-only one.
        guard let bookmark = defaults.data(forKey: Self.bookmarkKey) else { return false }
        return defaults.data(forKey: Self.writableBookmarkKey) == bookmark
    }

    init(defaults: UserDefaults, favoriteID: String? = nil, temporaryBookmark: Data? = nil) {
        self.defaults = defaults
        self.favoriteID = favoriteID
        self.temporaryBookmark = temporaryBookmark
    }

    deinit {
        active?.url.stopAccessingSecurityScopedResource()
    }

    func loadFolder(for sort: DesktopSort = .name, includeModifiedDate: Bool = false,
                    path: [FolderStep] = [], includeHidden: Bool = false) async throws -> DesktopSnapshot? {
        try await withFolderAccess { url, identity in
            try await Self.snapshot(of: url, identity: identity, sort: sort,
                                    includeModifiedDate: includeModifiedDate, path: path, includeHidden: includeHidden)
        }
    }

    @concurrent
    nonisolated static func snapshot(of root: URL, identity: String, sort: DesktopSort,
                                     includeModifiedDate: Bool, path: [FolderStep] = [],
                                     includeHidden: Bool = false) async throws -> DesktopSnapshot {
        try Task.checkCancellation()
        let url = try folder(at: path, in: root, identity: identity)
        let items = try DesktopItem.contents(of: url, for: sort, includeModifiedDate: includeModifiedDate,
                                             includeHidden: includeHidden)
        try Task.checkCancellation()
        _ = try folder(at: path, in: root, identity: identity)
        return (url, items)
    }

    func validate(path: [FolderStep], folder: URL) -> Bool {
        guard let active, active.bookmark == bookmark,
              let current = try? Self.folder(at: path, in: active.url, identity: active.identity) else { return false }
        return current.standardizedFileURL == folder.standardizedFileURL
    }

    private nonisolated static func folder(at path: [FolderStep], in root: URL, identity: String) throws -> URL {
        guard folderIdentity(at: root) == identity else { throw AccessError.permissionDenied }
        var url = root
        for step in path {
            guard !["", ".", ".."].contains(step.name), !step.name.contains("/"), !step.name.contains("\0") else {
                throw AccessError.changedFolder
            }
            url.appendPathComponent(step.name, isDirectory: true)
            guard FileIdentity(url) == step.identity, isBrowsable(url) else { throw AccessError.changedFolder }
        }
        return url
    }

    private nonisolated static func isBrowsable(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey])
        return values?.isDirectory == true && values?.isSymbolicLink == false && values?.isPackage == false
    }

    // Resolve the actual bookmark before trusting a saved path or a breadcrumb label.
    func steps(to target: URL) throws -> [FolderStep]? {
        try restoreFolder()
        guard let root = active?.url, target.pathComponents.starts(with: root.pathComponents) else { return nil }
        var folder = root
        return try target.pathComponents.dropFirst(root.pathComponents.count).map { name in
            folder.appendPathComponent(name, isDirectory: true)
            guard let identity = FileIdentity(folder), Self.isBrowsable(folder) else { throw AccessError.changedFolder }
            let hidden = try? folder.resourceValues(forKeys: [.isHiddenKey]).isHidden
            return FolderStep(name: name, identity: identity, isHidden: name.hasPrefix(".") || hidden == true)
        }
    }

    func pickFolder(asFavorite: Bool = false, parent: URL? = nil) async -> URL? {
        let panel = NSOpenPanel()
        if let parent {
            panel.title = String(localized: "Open Enclosing Folder")
            let name = FileManager.default.displayName(atPath: parent.path)
            panel.message = String(localized: "Allow access to “\(name)” until you quit the app. Your main folder and favorites will stay the same.")
            panel.prompt = String(localized: "Allow Access")
        } else {
            panel.title = asFavorite ? String(localized: "Add to Favorites") : String(localized: "Connect Folder")
            panel.message = String(localized: "Choose a folder to open or share its items, or move them to the Trash after confirmation.")
            panel.prompt = asFavorite ? String(localized: "Add to Favorites") : String(localized: "Connect")
        }
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = parent ?? active?.url ?? FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first

        NSApp.activate(ignoringOtherApps: true)
        let response = await withCheckedContinuation { continuation in
            panel.begin { continuation.resume(returning: $0) }
        }
        return response == .OK ? panel.url : nil
    }

    func chooseFavorite() async throws -> FavoriteFolder? {
        guard let url = await pickFolder(asFavorite: true) else { return nil }
        defer { url.stopAccessingSecurityScopedResource() }
        return try addFavorite(url)
    }

    static func folderRecord(_ url: URL) throws -> FavoriteFolder {
        guard let identity = folderIdentity(at: url), isBrowsable(url) else { throw AccessError.invalidFolder }
        let data = try url.bookmarkData(options: [.withSecurityScope])
        guard folderIdentity(at: url) == identity else { throw AccessError.changedFolder }
        return FavoriteFolder(id: identity, name: FileManager.default.displayName(atPath: url.path),
                              path: url.path, bookmark: data)
    }

    func addFavorite(_ url: URL) throws -> FavoriteFolder {
        // A legacy primary may not have been loaded since upgrading.
        if primaryIdentity == nil, defaults.data(forKey: Self.bookmarkKey) != nil {
            try? DesktopAccess(defaults: defaults).restoreFolder()
        }
        let entry = try Self.folderRecord(url)
        guard entry.id != primaryIdentity else { throw AccessError.duplicatePrimary }
        return try saveFavorite(entry)
    }

    private func readFavorites() throws -> [FavoriteFolder] {
        guard let value = defaults.object(forKey: Self.favoritesKey) else { return [] }
        guard let data = value as? Data,
              let saved = try? PropertyListDecoder().decode([FavoriteFolder].self, from: data) else {
            throw AccessError.invalidFavorites
        }
        return saved
    }

    private func saveFavorite(_ entry: FavoriteFolder) throws -> FavoriteFolder {
        var saved = try readFavorites()
        if let index = saved.firstIndex(where: { $0.id == entry.id }) {
            if saved[index] == entry { return entry }
            saved[index] = entry
        } else {
            saved.append(entry)
        }
        defaults.set(try PropertyListEncoder().encode(saved), forKey: Self.favoritesKey)
        return entry
    }

    func moveFavorite(id: String, to index: Int, order: [String]) throws -> [FavoriteFolder]? {
        // Keep any bookmarks refreshed since these rows were displayed.
        var saved = try readFavorites()
        guard saved.map(\.id) == order, Set(order).count == order.count,
              let source = order.firstIndex(of: id), saved.indices.contains(index), source != index else { return nil }
        let moved = saved.remove(at: source)
        saved.insert(moved, at: index)
        defaults.set(try PropertyListEncoder().encode(saved), forKey: Self.favoritesKey)
        return saved
    }

    func removeFavorite(id: String) {
        var saved = favorites
        guard let index = saved.firstIndex(where: { $0.id == id }) else { return }
        saved.remove(at: index)
        guard let data = try? PropertyListEncoder().encode(saved) else { return }
        defaults.set(data, forKey: Self.favoritesKey)
        if favoriteID == id {
            active?.url.stopAccessingSecurityScopedResource()
            active = nil
        }
    }

    func connect(_ url: URL, for sort: DesktopSort, includeModifiedDate: Bool,
                 includeHidden: Bool = false) async throws -> DesktopSnapshot {
        // NSOpenPanel starts this scope; keep it only after the new connection succeeds.
        var connected = false
        defer {
            if !connected { url.stopAccessingSecurityScopedResource() }
        }
        guard favoriteID == nil, let identity = Self.folderIdentity(at: url) else { throw AccessError.invalidFolder }
        let snapshot = try await Self.snapshot(of: url, identity: identity, sort: sort,
                                               includeModifiedDate: includeModifiedDate, includeHidden: includeHidden)
        let bookmark = try url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        guard Self.folderIdentity(at: url) == identity else { throw AccessError.changedFolder }
        saveBookmark(bookmark, writable: true, identity: identity, url: url)
        removeFavorite(id: identity)
        active?.url.stopAccessingSecurityScopedResource()
        active = (url, bookmark, identity)
        connected = true
        return snapshot
    }

    func open(_ item: DesktopItem, in folder: URL, path: [FolderStep] = [],
              launch: (URL) async throws -> Void = openWithWorkspace) async throws {
        let result: Bool? = try await withFolderAccess { root, identity in
            let current = try Self.folder(at: path, in: root, identity: identity)
            guard current.standardizedFileURL == folder.standardizedFileURL, item.isChild(of: current) else {
                throw AccessError.changedFolder
            }
            guard let identity = item.fileIdentity, identity == FileIdentity(item.url) else {
                throw AccessError.changedItem
            }
            try await launch(item.url)
            return true
        }
        guard result == true else { throw AccessError.permissionDenied }
    }

    static func openWithWorkspace(_ url: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            NSWorkspace.shared.open(url, configuration: .init()) { app, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if app != nil {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: AccessError.openFailed)
                }
            }
        }
    }

    func rename(_ item: DesktopItem, to name: String, in folder: URL, path: [FolderStep] = []) async throws -> FileSelectionKey {
        guard hasWritableBookmark else { throw AccessError.reconnectForRename }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !name.hasPrefix("."),
              !name.contains("/"), !name.utf8.contains(0) else { throw AccessError.invalidName }
        guard let result = try await withFolderAccess({ root, identity in
            try await Self.rename(item, to: name, in: folder, root: root, identity: identity, path: path)
        }) else { throw AccessError.permissionDenied }
        return result
    }

    @concurrent
    private nonisolated static func rename(_ item: DesktopItem, to name: String, in folder: URL,
                                           root: URL, identity: String, path: [FolderStep]) async throws -> FileSelectionKey {
        // Pin both names to the same open directory, even if its path changes during the operation.
        let fd = Darwin.open(folder.path, O_DIRECTORY | O_RDONLY | O_CLOEXEC)
        guard fd >= 0 else { throw AccessError.permissionDenied }
        defer { close(fd) }
        let current = try Self.folder(at: path, in: root, identity: identity)
        var info = stat()
        guard current.standardizedFileURL == folder.standardizedFileURL, item.isChild(of: current),
              fstat(fd, &info) == 0, FileIdentity(info) == FileIdentity(current, followingSymlinks: true) else {
            throw AccessError.changedFolder
        }
        let oldName = item.url.lastPathComponent
        guard let key = item.selectionKey, fstatat(fd, oldName, &info, AT_SYMLINK_NOFOLLOW) == 0,
              FileIdentity(info) == key.identity else { throw AccessError.changedItem }
        if name == oldName { return key }
        // An existence check before a regular rename could still overwrite a concurrent save.
        guard renameatx_np(fd, oldName, fd, name, UInt32(RENAME_EXCL)) == 0 else {
            let code = errno
            if code == EEXIST { throw AccessError.nameInUse }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
        let url = folder.appendingPathComponent(name, isDirectory: item.url.hasDirectoryPath)
        return FileSelectionKey(url: url, identity: key.identity)
    }

    func moveToTrash(_ items: [DesktopItem], in folder: URL, path: [FolderStep] = []) async throws {
        guard hasWritableBookmark else { throw AccessError.reconnectForTrash }
        let done = try await withFolderAccess { root, identity in
            try await Task.detached(priority: .userInitiated) {
                let current = try Self.folder(at: path, in: root, identity: identity)
                guard current.standardizedFileURL == folder.standardizedFileURL,
                      let expected = path.isEmpty ? identity : Self.folderIdentity(at: current) else {
                    throw AccessError.changedFolder
                }
                try Self.moveToTrash(items, within: current, expectedFolder: expected) { url in
                    if !path.isEmpty { _ = try Self.folder(at: path, in: root, identity: identity) }
                    try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                }
            }.value
            return true
        }
        guard done == true else { throw AccessError.permissionDenied }
    }

    nonisolated static func moveToTrash(_ items: [DesktopItem], within folder: URL, expectedFolder: String? = nil,
                                        recycle: (URL) throws -> Void) throws {
        guard let directory = FileIdentity(folder, followingSymlinks: true),
              expectedFolder == nil || expectedFolder == folderIdentity(at: folder),
              items.allSatisfy({ $0.isChild(of: folder) }) else { throw AccessError.changedFolder }
        var failures = 0
        var firstFailure: (String, Error)?
        for item in items {
            do {
                guard directory == FileIdentity(folder, followingSymlinks: true) else { throw AccessError.changedFolder }
                guard let identity = item.fileIdentity, identity == FileIdentity(item.url) else {
                    throw AccessError.changedItem
                }
                try recycle(item.url)
            } catch {
                if firstFailure == nil { firstFailure = (item.name, error) }
                failures += 1
            }
        }
        if let (name, error) = firstFailure {
            throw AccessError.trashFailed(failures, items.count, name, error.localizedDescription)
        }
    }

    private func withFolderAccess<T>(_ body: (URL, String) async throws -> T) async throws -> T? {
        try restoreFolder()
        guard let active else { return nil }
        // An operation keeps its own scope while a new connection replaces the active one.
        guard active.url.startAccessingSecurityScopedResource() else { throw AccessError.permissionDenied }
        defer { active.url.stopAccessingSecurityScopedResource() }
        return try await body(active.url, active.identity)
    }

    private func restoreFolder() throws {
        let data = bookmark
        if let active, active.bookmark == data, Self.folderIdentity(at: active.url) == active.identity { return }
        active?.url.stopAccessingSecurityScopedResource()
        active = nil
        guard let data else { return }
        var stale = false
        let url = try URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope, .withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
        guard url.isFileURL, url.startAccessingSecurityScopedResource() else {
            throw AccessError.permissionDenied
        }
        do {
            guard let identity = Self.folderIdentity(at: url) else { throw AccessError.permissionDenied }
            if let favoriteID {
                guard identity == favoriteID, Self.isBrowsable(url) else { throw AccessError.permissionDenied }
            } else if let record = primaryRecord {
                guard record["identity"] as? String == identity else { throw AccessError.permissionDenied }
            } else {
                // Older bookmarks have no saved inode. A stale one can resolve to a replacement at the old path.
                guard !stale, Self.matchesLegacyBookmark(data, at: url) else { throw AccessError.permissionDenied }
            }
            var restored = data
            let writable = hasWritableBookmark
            if stale {
                restored = try url.bookmarkData(
                    options: writable ? [.withSecurityScope] : [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                guard Self.folderIdentity(at: url) == identity else { throw AccessError.changedFolder }
            }
            if temporaryBookmark != nil {
                temporaryBookmark = restored
            } else if favoriteID != nil {
                _ = try saveFavorite(FavoriteFolder(id: identity, name: FileManager.default.displayName(atPath: url.path),
                                                    path: url.path, bookmark: restored))
            } else if stale {
                saveBookmark(restored, writable: writable, identity: identity, url: url)
            } else if primaryName != FileManager.default.displayName(atPath: url.path) {
                remember(identity, for: restored, url: url)
            }
            active = (url, restored, identity)
        } catch {
            url.stopAccessingSecurityScopedResource()
            throw error
        }
    }

    nonisolated static func folderIdentity(at url: URL) -> String? {
        var info = stat()
        guard url.isFileURL, stat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else { return nil }
        // Use the persistent volume UUID across disk remounts when the filesystem supplies it.
        let path = URL(fileURLWithPath: url.path, isDirectory: true).resolvingSymlinksInPath()
        let uuid = try? path.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString
        if let uuid { return "\(uuid):\(info.st_ino)" }
        // A mount without a UUID may reuse a device number; also check the directory's birth time.
        return "device-\(info.st_dev):\(info.st_ino):\(info.st_birthtimespec.tv_sec):\(info.st_birthtimespec.tv_nsec)"
    }

    private static func matchesLegacyBookmark(_ data: Data, at url: URL) -> Bool {
        let keys: Set<URLResourceKey> = [.volumeUUIDStringKey, .creationDateKey]
        let saved = URL.resourceValues(forKeys: keys, fromBookmarkData: data)
        let current = try? URL(fileURLWithPath: url.path, isDirectory: true).resourceValues(forKeys: keys)
        if let volume = saved?.volumeUUIDString, volume != current?.volumeUUIDString { return false }
        if let creation = saved?.creationDate, creation != current?.creationDate { return false }
        return true
    }

    private func remember(_ identity: String, for bookmark: Data, url: URL) {
        defaults.set(["identity": identity, "bookmark": bookmark, "name": FileManager.default.displayName(atPath: url.path)],
                     forKey: Self.folderIdentityKey)
    }

    private func saveBookmark(_ data: Data, writable: Bool, identity: String, url: URL) {
        remember(identity, for: data, url: url)
        defaults.set(data, forKey: Self.bookmarkKey)
        if writable { defaults.set(data, forKey: Self.writableBookmarkKey) }
    }

    enum AccessError: LocalizedError {
        case invalidFolder, permissionDenied, changedFolder, openFailed, reconnectForTrash, changedItem
        case duplicatePrimary, invalidFavorites, wrongParent
        case reconnectForRename, invalidName, nameInUse
        case trashFailed(Int, Int, String, String)

        var errorDescription: String? {
            switch self {
            case .reconnectForRename: return String(localized: "Reconnect this folder once to allow renaming items.")
            case .invalidName: return String(localized: "Enter a name without a slash or a leading period.")
            case .nameInUse: return String(localized: "An item with this name already exists. Choose another name.")
            case .duplicatePrimary: return String(localized: "This folder is already connected as the main folder.")
            case .invalidFavorites: return String(localized: "Could not read saved favorites.")
            case .invalidFolder: return String(localized: "Choose a folder to connect.")
            case .permissionDenied: return String(localized: "Cannot access this folder. Please reconnect it.")
            case .changedFolder: return String(localized: "The connected folder has changed. Refresh the file list.")
            case .wrongParent: return String(localized: "Please select the requested folder.")
            case .openFailed: return String(localized: "The file could not be opened in its default app.")
            case .reconnectForTrash: return String(localized: "Reconnect this folder once to allow moving items to the Trash.")
            case .changedItem: return String(localized: "This item has changed. Refresh the file list and select it again.")
            case let .trashFailed(failed, total, name, detail):
                return String(localized: "Could not move \(failed) of \(total) items to the Trash.\n\(name): \(detail)")
            }
        }
    }
}

extension DesktopAccess {
    func paste(_ contents: ClipboardFiles, in folder: URL, path: [FolderStep]) async throws {
        guard hasWritableBookmark else { throw ClipboardFiles.Problem.readOnly }
        let saved = try await withFolderAccess { root, identity in
            try await contents.save(in: folder) {
                let current = try Self.folder(at: path, in: root, identity: identity)
                guard current.standardizedFileURL == folder.standardizedFileURL else { throw AccessError.changedFolder }
            }
            return true
        }
        guard saved == true else { throw AccessError.permissionDenied }
    }
}

extension DesktopAccess {
    func perform(_ operation: FolderOperation, on files: [DesktopItem], from source: DesktopAccess,
                 sourcePath: [FolderStep], targetPath: [FolderStep]) async throws -> [FileSelectionKey] {
        guard hasWritableBookmark else { throw AccessError.permissionDenied }
        if case .move = operation, !source.hasWritableBookmark { throw AccessError.permissionDenied }
        // Retain both scopes until all staging and publication have finished, even after a spring-loaded switch.
        let result = try await withFolderAccess { targetRoot, targetID in
            let target = try Self.folder(at: targetPath, in: targetRoot, identity: targetID)
            let input = files.isEmpty ? self : source
            let path = files.isEmpty ? targetPath : sourcePath
            guard let keys = try await input.withFolderAccess({ sourceRoot, sourceID in
                let origin = try Self.folder(at: path, in: sourceRoot, identity: sourceID)
                return try await operation.run(files, from: origin, to: target) {
                    _ = try Self.folder(at: targetPath, in: targetRoot, identity: targetID)
                    _ = try Self.folder(at: path, in: sourceRoot, identity: sourceID)
                }
            }) else { throw AccessError.permissionDenied }
            return keys
        }
        guard let result else { throw AccessError.permissionDenied }
        return result
    }
}
