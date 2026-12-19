import AppKit
import Combine

struct FolderLocation: Equatable {
    var favoriteID: String?
    var path: [FolderStep] = []
}

enum FolderDestination {
    case root(String?), child(DesktopItem), ancestor(Int), branch(FolderLocation), back, forward
    case enclosing(URL)
}

@MainActor
final class DesktopStore: ObservableObject {
    @Published private(set) var items: [DesktopItem] = []
    @Published private(set) var filter = FolderFilter()
    var totalItemCount: Int { sortedItems.count }
    var isFilteringDates: Bool { filter.modifiedToday && !hasModifiedDates && !sortedItems.isEmpty }
    @Published private(set) var isLoading = false
    @Published private(set) var isChoosingFolder = false
    @Published private(set) var folderURL: URL?
    @Published private(set) var hasConnection: Bool
    @Published private(set) var errorMessage: String?
    @Published private(set) var isTrashing = false
    @Published private(set) var openingURL: URL?
    @Published private(set) var sortCriterion: DesktopSort
    @Published var sortDirection: DesktopSortDirection {
        didSet {
            defaults.set(sortDirection.rawValue, forKey: "desktopSortDirection")
            sortItems()
        }
    }

    private let defaults: UserDefaults
    private var access: DesktopAccess
    // Parents granted from the path bar last only for this process, including Back and Forward.
    private var sessionFolders: [String: FavoriteFolder] = [:]
    private let loadFolder: ((DesktopSort, Bool) async throws -> DesktopSnapshot?)?
    @Published private(set) var favorites: [FavoriteFolder]
    @Published private(set) var location = FolderLocation()
    @Published private(set) var isNavigating = false
    private var backHistory: [FolderLocation] = []
    private var forwardHistory: [FolderLocation] = []
    private(set) var subfolders: [DesktopItem] = []
    private(set) var treeRevision = 0
    var primaryName: String? { access.primaryName }
    var canGoBack: Bool { !backHistory.isEmpty }
    var canGoForward: Bool { !forwardHistory.isEmpty }
    var canNavigate: Bool { !isNavigating && !isChoosingFolder && !isTrashing && openingURL == nil }

    private var sortedItems: [DesktopItem] = []
    private var hasModifiedDates = false
    private var needsModifiedDates: Bool { filter.modifiedToday || sortCriterion == .modified }
    private var folderIdentity: String?
    private var generation = 0
    private var operationError: String?

    convenience init(defaults: UserDefaults = .standard,
                     loadFolder: @escaping (DesktopSort) async throws -> DesktopSnapshot?) {
        self.init(defaults: defaults) { sort, _ in try await loadFolder(sort) }
    }

    init(
        defaults: UserDefaults = .standard,
        loadFolder: ((DesktopSort, Bool) async throws -> DesktopSnapshot?)? = nil
    ) {
        let access = DesktopAccess(defaults: defaults)
        self.defaults = defaults
        self.sortCriterion = DesktopSort(rawValue: defaults.string(forKey: "desktopSort") ?? "") ?? .name
        self.sortDirection = DesktopSortDirection(rawValue: defaults.string(forKey: "desktopSortDirection") ?? "") ?? .ascending
        self.access = access
        let favorites = access.favorites
        self.favorites = favorites
        self.hasConnection = access.hasBookmark || !favorites.isEmpty
        self.loadFolder = loadFolder
    }

    func setFilter(_ filter: FolderFilter) async {
        guard self.filter != filter else { return }
        let enteringToday = filter.modifiedToday && !self.filter.modifiedToday
        self.filter = filter
        projectItems()
        // A running refresh started without the date requirement. Supersede it,
        // but never re-enumerate for query edits, extension filters or clearing.
        if enteringToday && (isLoading || (!hasModifiedDates && folderURL != nil)) {
            await refresh()
        }
    }

    func refresh(applying filter: FolderFilter) async {
        self.filter = filter
        projectItems()
        await refresh()
    }

    func refresh() async {
        guard !isChoosingFolder, !isNavigating else { return }
        generation += 1
        let request = generation
        let includeModifiedDate = needsModifiedDates
        isLoading = true
        defer {
            if request == generation { isLoading = false }
        }
        do {
            let snapshot: DesktopSnapshot?
            if let loadFolder {
                snapshot = try await loadFolder(sortCriterion, includeModifiedDate)
            } else {
                snapshot = try await access.loadFolder(for: sortCriterion, includeModifiedDate: includeModifiedDate,
                                                       path: location.path)
            }
            guard request == generation else { return }
            treeRevision += 1
            apply(snapshot, includesModifiedDate: includeModifiedDate)
            errorMessage = operationError
        } catch {
            guard request == generation else { return }
            folderURL = nil
            folderIdentity = nil
            sortedItems = []
            subfolders = []
            hasModifiedDates = false
            items = []
            hasConnection = access.hasBookmark || hasConnection
            let loadError = String(localized: "Could not load the file list.\n\(error.localizedDescription)")
            errorMessage = [operationError, loadError].compactMap { $0 }.joined(separator: "\n")
        }
    }

    @discardableResult
    func chooseFolder() async -> Bool {
        guard canNavigate else { return false }
        var changed = false
        generation += 1
        isLoading = false
        isChoosingFolder = true
        let requestedSort = sortCriterion
        let includeModifiedDate = needsModifiedDates
        do {
            let primary = location.favoriteID == nil ? access : DesktopAccess(defaults: defaults)
            if let snapshot = try await primary.chooseFolder(for: requestedSort, includeModifiedDate: includeModifiedDate) {
                treeRevision += 1
                access = primary
                resetHistory()
                filter = FolderFilter()
                changed = true
                apply(snapshot, includesModifiedDate: includeModifiedDate)
                operationError = nil
                errorMessage = nil
            }
        } catch {
            errorMessage = String(localized: "Could not connect the folder.\n\(error.localizedDescription)")
        }
        isChoosingFolder = false
        if hasConnection && (isFilteringDates || (sortCriterion != requestedSort && sortCriterion != .name)) {
            await refresh()
        }
        return changed
    }

    func chooseFavorite() async -> Bool {
        guard canNavigate else { return false }
        isChoosingFolder = true
        generation += 1
        isLoading = false
        let favorite: FavoriteFolder?
        do {
            favorite = try await access.chooseFavorite()
        } catch {
            operationError = error.localizedDescription
            errorMessage = operationError
            favorite = nil
        }
        isChoosingFolder = false
        guard let favorite else { return false }
        sessionFolders.removeValue(forKey: favorite.id)
        favorites = access.favorites
        return await navigate(.root(favorite.id))
    }

    @discardableResult
    func removeFavorite(id: String) async -> Bool {
        guard canNavigate, favorites.contains(where: { $0.id == id }) else { return false }
        access.removeFavorite(id: id)
        favorites = access.favorites
        backHistory.removeAll { $0.favoriteID == id }
        forwardHistory.removeAll { $0.favoriteID == id }
        guard location.favoriteID == id else { return false }
        returnToPrimary()
        await refresh()
        return true
    }

    private func resetHistory() {
        backHistory.removeAll()
        forwardHistory.removeAll()
        location = FolderLocation()
    }

    // App Shortcuts always target the user's original connection, even from a nested favorite.
    func returnToPrimary() {
        generation += 1
        isNavigating = false
        isLoading = false
        let switching = location != FolderLocation()
        resetHistory()
        guard switching else { return }
        access = DesktopAccess(defaults: defaults)
        filter = FolderFilter()
        dismissError()
        apply(nil, includesModifiedDate: false)
    }

    // A disclosure triangle reads just its immediate children, without changing the file pane.
    func folders(in parent: FolderLocation) async throws -> [FolderStep] {
        guard parent.favoriteID == location.favoriteID else { throw DesktopAccess.AccessError.changedFolder }
        let folders: [DesktopItem]
        if parent == location {
            folders = subfolders
        } else {
            let source = access
            guard let snapshot = try await source.loadFolder(path: parent.path), source === access else {
                throw DesktopAccess.AccessError.changedFolder
            }
            folders = snapshot.items.filter(\.isDirectory)
        }
        return DesktopSort.name.sorted(folders, direction: .ascending).compactMap { folder in
            guard let identity = folder.fileIdentity else { return nil }
            return FolderStep(name: folder.url.lastPathComponent, identity: identity)
        }
    }

    private func connection(_ id: String?) -> DesktopAccess {
        DesktopAccess(defaults: defaults, favoriteID: id, temporaryBookmark: id.flatMap { sessionFolders[$0]?.bookmark })
    }

    private func enclosingLocation(_ url: URL, request: (URL) async -> URL?) async throws -> FolderLocation? {
        guard let folderURL, url.isFileURL, !url.pathComponents.contains(".."),
              folderURL.pathComponents.starts(with: url.pathComponents),
              url.pathComponents.count < folderURL.pathComponents.count - location.path.count else { return nil }

        // A favorite can itself be nested inside the main folder or a different favorite.
        let matches = (favorites + sessionFolders.values).filter {
            url.pathComponents.starts(with: URL(fileURLWithPath: $0.path, isDirectory: true).pathComponents)
        }.sorted { $0.path.count > $1.path.count }
        for entry in matches {
            if let steps = try? connection(entry.id).steps(to: url) {
                return FolderLocation(favoriteID: entry.id, path: steps)
            }
        }
        if location.favoriteID != nil, let steps = try? connection(nil).steps(to: url) {
            return FolderLocation(path: steps)
        }

        guard let selected = await request(url) else { return nil }
        defer { selected.stopAccessingSecurityScopedResource() }
        guard selected.standardizedFileURL.path == url.standardizedFileURL.path else {
            throw DesktopAccess.AccessError.changedFolder
        }
        let record = try DesktopAccess.folderRecord(selected)
        if record.id == access.primaryIdentity { return FolderLocation() }
        if !favorites.contains(where: { $0.id == record.id }) { sessionFolders[record.id] = record }
        return FolderLocation(favoriteID: record.id)
    }

    @discardableResult
    func navigate(_ destination: FolderDestination, willRequestAccess: () -> Void = {}) async -> Bool {
        guard canNavigate else { return false }
        var target = location
        switch destination {
        case .root(let id):
            guard id == nil || favorites.contains(where: { $0.id == id }) else { return false }
            target = FolderLocation(favoriteID: id)
        case .branch(let branch):
            guard branch.favoriteID == location.favoriteID else { return false }
            target = branch
        case .ancestor(let depth):
            guard location.path.indices.contains(depth) else { return false }
            target.path = Array(location.path.prefix(depth))
        case .enclosing(let url):
            isChoosingFolder = true
            defer { isChoosingFolder = false }
            let origin = location
            do {
                guard let parent = try await enclosingLocation(url, request: { parent in
                    willRequestAccess()
                    return await access.pickFolder(parent: parent)
                }), location == origin else { return false }
                target = parent
            } catch {
                operationError = error.localizedDescription
                errorMessage = operationError
                return false
            }
        case .child(let item):
            guard let folderURL, item.isChild(of: folderURL), let key = item.selectionKey,
                  subfolders.contains(where: { $0.selectionKey == key }) else { return false }
            target.path.append(FolderStep(name: item.url.lastPathComponent, identity: key.identity))
        case .back:
            guard let previous = backHistory.last else { return false }
            target = previous
        case .forward:
            guard let next = forwardHistory.last else { return false }
            target = next
        }

        generation += 1
        let request = generation
        isNavigating = true
        isLoading = true
        defer {
            if generation == request { isLoading = false; isNavigating = false }
        }
        // Keep the currently visible folder and its scope until the destination has loaded.
        let next = target.favoriteID == location.favoriteID ? access : connection(target.favoriteID)
        do {
            let dates = sortCriterion == .modified
            guard let snapshot = try await next.loadFolder(for: sortCriterion, includeModifiedDate: dates, path: target.path)
            else { throw DesktopAccess.AccessError.permissionDenied }
            guard request == generation else { return false }
            switch destination {
            case .back:
                backHistory.removeLast()
                forwardHistory.append(location)
            case .forward:
                forwardHistory.removeLast()
                backHistory.append(location)
            default:
                if target != location {
                    backHistory.append(location)
                    if backHistory.count > 50 { backHistory.removeFirst() }
                    forwardHistory.removeAll()
                }
            }
            if next !== access { treeRevision += 1 }
            access = next
            location = target
            filter = FolderFilter()
            apply(snapshot, includesModifiedDate: dates)
            dismissError()
            return true
        } catch {
            guard request == generation else { return false }
            // An unavailable location must not permanently block the rest of the history.
            if case .back = destination { backHistory.removeLast() }
            if case .forward = destination { forwardHistory.removeLast() }
            operationError = String(localized: "Could not load the file list.\n\(error.localizedDescription)")
            errorMessage = operationError
            return false
        }
    }

    private func apply(_ snapshot: DesktopSnapshot?, includesModifiedDate: Bool) {
        folderURL = snapshot?.url
        favorites = access.favorites
        folderIdentity = folderURL.flatMap(DesktopAccess.folderIdentity(at:))
        hasModifiedDates = includesModifiedDate && snapshot != nil
        sortedItems = snapshot?.items ?? []
        sortItems()
        hasConnection = snapshot != nil || access.hasBookmark || !favorites.isEmpty
    }

    func setSortCriterion(_ criterion: DesktopSort) async {
        guard !isNavigating, sortCriterion != criterion else { return }
        sortCriterion = criterion
        defaults.set(criterion.rawValue, forKey: "desktopSort")
        if criterion == .name {
            sortItems()
        } else if !isChoosingFolder && (hasConnection || isLoading) {
            await refresh()
        }
    }

    func open(_ item: DesktopItem) async -> Bool {
        guard !isFilteringDates, canNavigate else { return false }
        guard let folderURL, let key = item.selectionKey, items.contains(where: { $0.selectionKey == key }) else {
            operationError = DesktopAccess.AccessError.changedFolder.localizedDescription
            errorMessage = operationError
            return false
        }
        openingURL = item.url
        defer { openingURL = nil }
        do {
            try await access.open(item, in: folderURL, path: location.path)
            operationError = nil
            errorMessage = nil
            return true
        } catch {
            let message = String(localized: "Could not open “\(item.name)”.\n\(error.localizedDescription)")
            operationError = message
            errorMessage = message
            return false
        }
    }

    func reportError(_ message: String) {
        errorMessage = message
    }

    func dismissError() {
        operationError = nil
        errorMessage = nil
    }

    private func sortItems() {
        sortedItems = sortCriterion.sorted(sortedItems, direction: sortDirection)
        subfolders = sortedItems.filter(\.isDirectory)
        projectItems()
    }

    private func projectItems() {
        // Preserve matching selections while the first date lookup is pending.
        // The view hides this interim projection and all item actions are blocked.
        var projection = filter
        if isFilteringDates { projection.modifiedToday = false }
        items = projection.applying(to: sortedItems)
    }

    func moveToTrash(_ selection: [DesktopItem]) async {
        guard !selection.isEmpty, !isFilteringDates, canNavigate else { return }
        guard let folderURL, containsSelection(selection, in: folderURL) else {
            operationError = DesktopAccess.AccessError.changedItem.localizedDescription
            errorMessage = operationError
            return
        }
        isTrashing = true
        defer { isTrashing = false }
        do {
            try await access.moveToTrash(selection, in: folderURL, path: location.path)
            operationError = nil
        } catch {
            operationError = error.localizedDescription
        }
        await refresh()
    }

    func dragURLs(for selection: [DesktopItem]) -> [URL] {
        guard !selection.isEmpty, !isFilteringDates, canNavigate else { return [] }
        guard let folderURL, let folderIdentity, folderIdentity == DesktopAccess.folderIdentity(at: folderURL),
              loadFolder != nil || access.validate(path: location.path, folder: folderURL),
              containsSelection(selection, in: folderURL) else {
            errorMessage = DesktopAccess.AccessError.changedFolder.localizedDescription
            return []
        }
        for item in selection {
            guard let identity = item.fileIdentity, identity == FileIdentity(item.url),
                  FileManager.default.isReadableFile(atPath: item.url.path) else {
                errorMessage = String(localized: "Could not share “\(item.name)”. Refresh or reconnect the folder.")
                return []
            }
        }
        // The connected folder's security scope stays active while this store is retained.
        return selection.map(\.url)
    }

    private func containsSelection(_ selection: [DesktopItem], in folder: URL) -> Bool {
        var current = Set(items.compactMap(\.selectionKey))
        return selection.allSatisfy { item in
            guard item.isChild(of: folder), let key = item.selectionKey else { return false }
            return current.remove(key) != nil
        }
    }
}
