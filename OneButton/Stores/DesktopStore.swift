import AppKit
import Combine

struct FolderLocation: Equatable {
    var favoriteID: String?
    var path: [FolderStep] = []
}

private struct SavedFolder: Codable {
    let rootID: String
    let path: [FolderStep]

    static func read(_ defaults: UserDefaults) -> Self? {
        guard let data = defaults.data(forKey: "lastFolder") else { return nil }
        return try? PropertyListDecoder().decode(Self.self, from: data)
    }
}

private struct FolderSettings {
    var layout: DesktopLayout
    var iconSize: DesktopIconSize
    var sort: DesktopSort
    var direction: DesktopSortDirection
    var foldersFirst: Bool

    init(_ defaults: UserDefaults, root: String?) {
        let local = root.flatMap { defaults.dictionary(forKey: "folderSettings." + $0) }
        func value(_ key: String) -> String {
            local?[key] as? String ?? defaults.string(forKey: key) ?? ""
        }
        layout = DesktopLayout(rawValue: value("desktopLayout")) ?? .list
        iconSize = DesktopIconSize(rawValue: value("desktopIconSize")) ?? .medium
        sort = DesktopSort(rawValue: value("desktopSort")) ?? .name
        direction = DesktopSortDirection(rawValue: value("desktopSortDirection")) ?? .ascending
        foldersFirst = local?["foldersFirst"] as? Bool ?? defaults.bool(forKey: "foldersFirst")
    }

    func save(_ defaults: UserDefaults, root: String?) {
        let values: [String: Any] = [
            "desktopLayout": layout.rawValue, "desktopIconSize": iconSize.rawValue,
            "desktopSort": sort.rawValue, "desktopSortDirection": direction.rawValue,
            "foldersFirst": foldersFirst
        ]
        if let root {
            defaults.set(values, forKey: "folderSettings." + root)
        } else {
            for (key, value) in values { defaults.set(value, forKey: key) }
        }
    }
}

enum FolderDestination {
    case root(String?), child(DesktopItem), ancestor(Int), branch(FolderLocation), back, forward
    case enclosing(URL), recent(FolderLocation)
}

@MainActor
final class DesktopStore: ObservableObject {
    @Published private(set) var items: [DesktopItem] = []
    @Published private(set) var filter = FolderFilter()
    var totalItemCount: Int { sortedItems.count }
    var isFilteringDates: Bool { filter.usesDates && !hasModifiedDates && !sortedItems.isEmpty }
    @Published private(set) var isLoading = false
    @Published private(set) var isChoosingFolder = false
    @Published private(set) var folderURL: URL?
    @Published private(set) var hasConnection: Bool
    @Published private(set) var errorMessage: String?
    @Published private(set) var isChangingFiles = false
    @Published private(set) var openingURLs = Set<URL>()
    private var openRevision = 0
    @Published private var settings: FolderSettings
    @Published private(set) var showHiddenFiles = false
    @Published var rememberFolderSettings: Bool {
        didSet {
            defaults.set(rememberFolderSettings, forKey: "rememberFolderSettings")
            let oldSort = sortCriterion
            settings = settingsForRoot(treeRootID)
            projectItems(resort: true)
            if sortCriterion != oldSort && sortCriterion != .name && hasConnection {
                Task { [weak self, generation] in
                    guard let self, generation == self.generation else { return }
                    await self.refresh()
                }
            }
        }
    }
    @Published var restoreLastFolder: Bool {
        didSet {
            defaults.set(restoreLastFolder, forKey: "restoreLastFolder")
            if restoreLastFolder { saveLastFolder() }
            else { defaults.removeObject(forKey: "lastFolder") }
        }
    }
    var layout: DesktopLayout {
        get { settings.layout }
        set { settings.layout = newValue; saveSettings() }
    }
    var iconSize: DesktopIconSize {
        get { settings.iconSize }
        set { settings.iconSize = newValue; saveSettings() }
    }
    var foldersFirst: Bool {
        get { settings.foldersFirst }
        set { settings.foldersFirst = newValue; saveSettings(); projectItems(resort: true) }
    }
    var sortCriterion: DesktopSort { settings.sort }
    var sortDirection: DesktopSortDirection {
        get { settings.direction }
        set { settings.direction = newValue; saveSettings(); projectItems(resort: true) }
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
    private(set) var currentFolderRevision = 0
    var treeRootID: String? { location.favoriteID ?? access.primaryIdentity }
    var primaryName: String? { access.primaryName }
    var canGoBack: Bool { !backHistory.isEmpty }
    var canGoForward: Bool { !forwardHistory.isEmpty }
    var canNavigate: Bool { !isNavigating && !isChoosingFolder && !isChangingFiles }

    private var sortedItems: [DesktopItem] = []
    private var searchParents = [String: [FolderStep]]()
    private var projection: Task<Void, Never>?
    private var needsSort = false
    @Published private(set) var isProjecting = false
    var canUseItems: Bool {
        canNavigate && !isFilteringDates && !isProjecting &&
            !(isLoading && (filter.includeSubfolders || filter.usesTags || !searchParents.isEmpty))
    }
    private var hasModifiedDates = false
    private var needsModifiedDates: Bool { filter.usesDates || sortCriterion == .modified }
    private var folderIdentity: String?
    private var listing: Task<SearchListing?, Error>?
    private var generation = 0 {
        didSet {
            listing?.cancel()
            listing = nil
            invalidateOpenCompletion()
        }
    }
    private var operationError: String?
    private var restoringLocation = false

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
        let favorites = access.favorites
        self.favorites = favorites
        self.hasConnection = access.hasBookmark || !favorites.isEmpty
        self.loadFolder = loadFolder
        let restore = defaults.bool(forKey: "restoreLastFolder")
        let remember = defaults.bool(forKey: "rememberFolderSettings")
        self.restoreLastFolder = restore
        self.rememberFolderSettings = remember
        var start = FolderLocation()
        if restore, loadFolder == nil, let last = SavedFolder.read(defaults),
           !last.path.contains(where: { $0.isHidden || $0.name.hasPrefix(".") }) {
            if last.rootID == access.primaryIdentity { start.path = last.path }
            else if favorites.contains(where: { $0.id == last.rootID }) {
                start = FolderLocation(favoriteID: last.rootID, path: last.path)
            }
        }
        self.access = start.favoriteID.map { DesktopAccess(defaults: defaults, favoriteID: $0) } ?? access
        self.settings = FolderSettings(defaults, root: remember ? (start.favoriteID ?? access.primaryIdentity) : nil)
        self.location = start
        self.restoringLocation = start != FolderLocation()
    }

    private func settingsForRoot(_ id: String?) -> FolderSettings {
        FolderSettings(defaults, root: rememberFolderSettings ? id : nil)
    }

    private func saveSettings() {
        if rememberFolderSettings {
            guard let id = treeRootID, sessionFolders[id] == nil else { return }
            settings.save(defaults, root: id)
        } else {
            settings.save(defaults, root: nil)
        }
    }

    private func saveLastFolder() {
        guard restoreLastFolder, folderURL != nil, let id = treeRootID, sessionFolders[id] == nil,
              !location.path.contains(where: \.isHidden) else { return }
        let saved = SavedFolder(rootID: id, path: location.path)
        defaults.set(try? PropertyListEncoder().encode(saved), forKey: "lastFolder")
    }

    func toggleHiddenFiles() async {
        guard canNavigate else { return }
        if showHiddenFiles { resetHiddenFiles() }
        else { showHiddenFiles = true }
        await refresh()
    }

    func resetHiddenFiles() {
        guard showHiddenFiles else { return }
        showHiddenFiles = false
        // Clear cached hidden rows before the next popover appears, including during a pending reload.
        generation += 1
        isLoading = false
        isNavigating = false
        treeRevision += 1
        backHistory.removeAll { $0.path.contains(where: \.isHidden) }
        forwardHistory.removeAll { $0.path.contains(where: \.isHidden) }
        if let hidden = location.path.firstIndex(where: \.isHidden) {
            location.path.removeSubrange(hidden...)
            apply(nil, includesModifiedDate: false)
        } else {
            let hiddenParent: (DesktopItem) -> Bool = { [searchParents] item in
                item.isHidden || searchParents[item.url.deletingLastPathComponent().path]?.contains(where: \.isHidden) == true
            }
            sortedItems.removeAll(where: hiddenParent)
            subfolders.removeAll(where: \.isHidden)
            items.removeAll(where: hiddenParent)
            searchParents = searchParents.filter { !$0.value.contains(where: \.isHidden) }
            projectItems()
        }
    }

    func setFilter(_ filter: FolderFilter) async {
        guard self.filter != filter else { return }
        invalidateOpenCompletion()
        let reload = filter.includeSubfolders != self.filter.includeSubfolders
            || (filter.usesTags && !self.filter.usesTags && sortCriterion != .tags)
            || (filter.usesDates && !self.filter.usesDates && (isLoading || !hasModifiedDates))
        self.filter = filter
        if reload && (isLoading || folderURL != nil) {
            await refresh()
        } else {
            projectItems()
            await projection?.value
        }
    }

    func refresh(applying filter: FolderFilter) async {
        if self.filter != filter {
            self.filter = filter
            projectItems()
        }
        await refresh()
    }

    private func readListing(from source: DesktopAccess, path: [FolderStep], sort: DesktopSort, dates: Bool,
                             filter: FolderFilter = FolderFilter(),
                             loader: ((DesktopSort, Bool) async throws -> DesktopSnapshot?)? = nil) async throws -> SearchListing? {
        let task = Task { @MainActor [showHiddenFiles] () throws -> SearchListing? in
            try Task.checkCancellation()
            let result: DesktopSnapshot?
            if let loader { result = try await loader(sort, dates) }
            else {
                result = try await source.loadFolder(for: sort, includeModifiedDate: dates, path: path,
                                                     includeHidden: showHiddenFiles)
            }
            guard let result else { return nil }
            guard filter.includeSubfolders || filter.usesTags else { return SearchListing(snapshot: result) }
            let listing = try await SearchListing.build(result, sort: sort, dates: dates, hidden: showHiddenFiles,
                                                         filter: filter)
            guard loader != nil || source.validate(path: path, folder: result.url) else {
                throw DesktopAccess.AccessError.changedFolder
            }
            return listing
        }
        listing = task
        let request = generation
        defer { if request == generation { listing = nil } }
        return try await withTaskCancellationHandler {
            let result = try await task.value
            try Task.checkCancellation()
            return result
        } onCancel: { task.cancel() }
    }

    func refresh(passive: Bool = false) async {
        guard !isChoosingFolder, !isNavigating else { return }
        generation += 1
        let request = generation
        let includeModifiedDate = needsModifiedDates
        isLoading = true
        defer {
            if request == generation { isLoading = false }
        }
        do {
            let snapshot = try await readListing(from: access, path: location.path, sort: sortCriterion,
                                                 dates: includeModifiedDate, filter: filter, loader: loadFolder)
            guard request == generation else { return }
            if restoringLocation && snapshot == nil { throw DesktopAccess.AccessError.changedFolder }
            restoringLocation = false
            if !passive { treeRevision += 1 }
            currentFolderRevision += 1
            apply(snapshot?.snapshot, includesModifiedDate: includeModifiedDate, parents: snapshot?.parents ?? [:])
            errorMessage = operationError ?? (snapshot?.incomplete == true ? String(localized: "Some subfolders could not be searched.") : nil)
            await projection?.value
        } catch is CancellationError {
            if request == generation && isFilteringDates {
                filter.date = .any
                projectItems()
            }
            return
        } catch {
            guard request == generation else { return }
            if restoringLocation {
                // A removed, disconnected or replaced path must never reopen a namesake.
                defaults.removeObject(forKey: "lastFolder")
                let requestedFilter = filter
                returnToPrimary()
                await refresh(applying: requestedFilter)
                return
            }
            projection?.cancel()
            projection = nil
            isProjecting = false
            folderURL = nil
            folderIdentity = nil
            sortedItems = []
            searchParents = [:]
            subfolders = []
            hasModifiedDates = false
            items = []
            hasConnection = access.hasBookmark || hasConnection
            let loadError = String(localized: "Could not load the file list.\n\(error.localizedDescription)")
            errorMessage = [operationError, loadError].compactMap { $0 }.joined(separator: "\n")
        }
    }

    @discardableResult
    func chooseFolder(request: (DesktopAccess) async -> URL? = { await $0.pickFolder() }) async -> Bool {
        guard canNavigate else { return false }
        var changed = false
        generation += 1
        isLoading = false
        isChoosingFolder = true
        var requestedSort = sortCriterion
        do {
            let primary = location.favoriteID == nil ? access : DesktopAccess(defaults: defaults)
            if let url = await request(primary) {
                let previous = primary.primaryIdentity
                let nextSettings = settingsForRoot(DesktopAccess.folderIdentity(at: url))
                requestedSort = nextSettings.sort
                let snapshot = try await primary.connect(url, for: requestedSort, includeModifiedDate: requestedSort == .modified,
                                                         includeHidden: showHiddenFiles)
                treeRevision += 1
                access = primary
                resetHistory()
                if let id = primary.primaryIdentity { sessionFolders.removeValue(forKey: id) }
                if let previous, previous != primary.primaryIdentity {
                    defaults.removeObject(forKey: "folderSettings." + previous)
                }
                if rememberFolderSettings { settings = nextSettings }
                filter = FolderFilter()
                changed = true
                apply(snapshot, includesModifiedDate: requestedSort == .modified)
                saveLastFolder()
                operationError = nil
                errorMessage = nil
            }
        } catch {
            operationError = String(localized: "Could not connect the folder.\n\(error.localizedDescription)")
            errorMessage = operationError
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
    func moveFavorite(id: String, to index: Int, order: [String]) -> Bool {
        guard canNavigate, order == favorites.map(\.id) else { return false }
        do {
            guard let moved = try access.moveFavorite(id: id, to: index, order: order) else { return false }
            favorites = moved
            return true
        } catch {
            reportError(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func removeFavorite(id: String) async -> Bool {
        guard canNavigate, favorites.contains(where: { $0.id == id }) else { return false }
        access.removeFavorite(id: id)
        defaults.removeObject(forKey: "folderSettings." + id)
        if SavedFolder.read(defaults)?.rootID == id { defaults.removeObject(forKey: "lastFolder") }
        favorites = access.favorites
        backHistory.removeAll { $0.favoriteID == id }
        forwardHistory.removeAll { $0.favoriteID == id }
        guard location.favoriteID == id else { return false }
        returnToPrimary()
        await refresh()
        return true
    }

    private func resetHistory() {
        restoringLocation = false
        backHistory.removeAll()
        forwardHistory.removeAll()
        location = FolderLocation()
    }

    // App Shortcuts always target the user's original connection, even from a nested favorite.
    func returnToPrimary() {
        resetHiddenFiles()
        generation += 1
        isNavigating = false
        isLoading = false
        let switching = location != FolderLocation()
        resetHistory()
        guard switching else { return }
        access = DesktopAccess(defaults: defaults)
        settings = settingsForRoot(access.primaryIdentity)
        filter = FolderFilter()
        dismissError()
        apply(nil, includesModifiedDate: false)
    }

    // A disclosure triangle reads just its immediate children, without changing the file pane.
    func folders(in parent: FolderLocation) async throws -> [FolderStep] {
        guard parent.favoriteID == location.favoriteID, showHiddenFiles || !parent.path.contains(where: \.isHidden)
        else { throw DesktopAccess.AccessError.changedFolder }
        let folders: [DesktopItem]
        if parent == location {
            folders = subfolders
        } else {
            let source = access
            let hidden = showHiddenFiles
            guard let snapshot = try await source.loadFolder(path: parent.path, includeHidden: hidden),
                  source === access, hidden == showHiddenFiles else {
                throw DesktopAccess.AccessError.changedFolder
            }
            folders = snapshot.items
        }
        return await Self.folderSteps(in: folders)
    }

    @concurrent
    private nonisolated static func folderSteps(in items: [DesktopItem]) async -> [FolderStep] {
        guard !Task.isCancelled else { return [] }
        return DesktopSort.name.sorted(items.filter(\.isDirectory), direction: .ascending).compactMap { folder in
            guard let identity = folder.fileIdentity else { return nil }
            return FolderStep(name: folder.url.lastPathComponent, identity: identity, isHidden: folder.isHidden)
        }
    }

    private func connection(_ id: String?) -> DesktopAccess {
        DesktopAccess(defaults: defaults, favoriteID: id, temporaryBookmark: id.flatMap { sessionFolders[$0]?.bookmark })
    }

    func enclosingLocation(_ url: URL, request: (URL) async -> URL?) async throws -> FolderLocation? {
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
            throw DesktopAccess.AccessError.wrongParent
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
        case .recent(let place):
            guard place.favoriteID == nil || favorites.contains(where: { $0.id == place.favoriteID }) else { return false }
            target = place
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
            guard let folderURL, let key = item.selectionKey else { return false }
            if let parent = parentLocation(of: item) {
                guard item.isDirectory, items.contains(where: { $0.selectionKey == key }) else { return false }
                target = parent
            } else {
                guard item.isChild(of: folderURL), subfolders.contains(where: { $0.selectionKey == key }) else { return false }
            }
            target.path.append(FolderStep(name: item.url.lastPathComponent, identity: key.identity, isHidden: item.isHidden))
        case .back:
            guard let previous = backHistory.last else { return false }
            target = previous
        case .forward:
            guard let next = forwardHistory.last else { return false }
            target = next
        }

        guard showHiddenFiles || !target.path.contains(where: \.isHidden) else { return false }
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
            let nextSettings = next === access ? settings : settingsForRoot(target.favoriteID ?? next.primaryIdentity)
            let dates = nextSettings.sort == .modified
            guard let snapshot = try await readListing(from: next, path: target.path, sort: nextSettings.sort, dates: dates)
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
            if next !== access {
                treeRevision += 1
                settings = nextSettings
            }
            restoringLocation = false
            access = next
            location = target
            filter = FolderFilter()
            apply(snapshot.snapshot, includesModifiedDate: dates)
            saveLastFolder()
            dismissError()
            // The caller clears the search field in this same turn. Don't suspend between resets.
            return true
        } catch is CancellationError {
            return false
        } catch {
            guard request == generation else { return false }
            // An unavailable location must not permanently block the rest of the history.
            if case .back = destination { backHistory.removeLast() }
            if case .forward = destination { forwardHistory.removeLast() }
            operationError = String(localized: "Could not load the file list.\n\(error.localizedDescription)")
            errorMessage = operationError
            // The Today toggle could not reload dates while navigation owned the listing.
            if isFilteringDates {
                isNavigating = false
                await refresh()
            }
            return false
        }
    }

    private func apply(_ snapshot: DesktopSnapshot?, includesModifiedDate: Bool, parents: [String: [FolderStep]] = [:]) {
        searchParents = parents
        if folderURL != snapshot?.url { items = [] }
        folderURL = snapshot?.url
        favorites = access.favorites
        folderIdentity = folderURL.flatMap(DesktopAccess.folderIdentity(at:))
        hasModifiedDates = includesModifiedDate && snapshot != nil
        sortedItems = snapshot?.items ?? []
        subfolders = sortedItems.filter { $0.isDirectory && !isNested($0) }
        projectItems(resort: true)
        hasConnection = snapshot != nil || access.hasBookmark || !favorites.isEmpty
    }

    func setSortCriterion(_ criterion: DesktopSort) async {
        guard !isNavigating, sortCriterion != criterion else { return }
        settings.sort = criterion
        saveSettings()
        if criterion == .name {
            projectItems(resort: true)
            await projection?.value
        } else if !isChoosingFolder && (hasConnection || isLoading) {
            await refresh()
        }
    }

    func invalidateOpenCompletion() {
        openRevision += 1
    }

    func open(_ item: DesktopItem, with application: URL?) async -> Bool {
        guard let application else { return await open(item) }
        return await open(item) { url in
            _ = try await NSWorkspace.shared.open([url], withApplicationAt: application, configuration: .init())
        }
    }

    func open(_ item: DesktopItem, launch: (URL) async throws -> Void = DesktopAccess.openWithWorkspace) async -> Bool {
        guard canUseItems, !openingURLs.contains(item.url) else { return false }
        invalidateOpenCompletion()
        let request = openRevision
        guard let folderURL, let key = item.selectionKey, items.contains(where: { $0.selectionKey == key }) else {
            operationError = DesktopAccess.AccessError.changedFolder.localizedDescription
            errorMessage = operationError
            return false
        }
        openingURLs.insert(item.url)
        defer { openingURLs.remove(item.url) }
        do {
            let parent = parentLocation(of: item)
            try await access.open(item, in: parent == nil ? folderURL : item.url.deletingLastPathComponent(),
                                  path: parent?.path ?? location.path, launch: launch)
            guard request == openRevision else { return false }
            dismissError()
            return true
        } catch {
            guard request == openRevision else { return false }
            let message = String(localized: "Could not open “\(item.name)”.\n\(error.localizedDescription)")
            operationError = message
            errorMessage = message
            return false
        }
    }

    func reportError(_ message: String, persist: Bool = false) {
        if persist { operationError = message }
        errorMessage = message
    }

    func dismissError() {
        operationError = nil
        errorMessage = nil
    }

    private func projectItems(resort: Bool = false) {
        projection?.cancel()
        needsSort = needsSort || resort
        // Preserve matching selections while the first date lookup is pending.
        // The view hides this interim projection and all item actions are blocked.
        var active = filter
        if isFilteringDates { active.date = .any }
        // Keep small lists synchronous so selection and key presses stay in the same event.
        if sortedItems.count < 256 {
            if needsSort { sortedItems = sortCriterion.sorted(sortedItems, direction: sortDirection, foldersFirst: foldersFirst) }
            needsSort = false
            items = active.applying(to: sortedItems)
            projection = nil
            isProjecting = false
            return
        }
        isProjecting = true
        let sort = needsSort ? sortCriterion : nil
        projection = Task { [sortedItems, sortDirection, foldersFirst, active] in
            let (ordered, visible) = await Self.project(sortedItems, sort: sort, direction: sortDirection,
                                                        foldersFirst: foldersFirst, filter: active)
            guard !Task.isCancelled else { return }
            self.sortedItems = ordered
            needsSort = false
            items = visible
            isProjecting = false
            projection = nil
        }
    }

    @concurrent
    private nonisolated static func project(_ source: [DesktopItem], sort: DesktopSort?,
                                            direction: DesktopSortDirection, foldersFirst: Bool,
                                            filter: FolderFilter) async -> ([DesktopItem], [DesktopItem]) {
        guard !Task.isCancelled else { return ([], []) }
        let ordered = sort?.sorted(source, direction: direction, foldersFirst: foldersFirst) ?? source
        guard !Task.isCancelled else { return ([], []) }
        return (ordered, filter.applying(to: ordered))
    }

    func rename(_ item: DesktopItem, to name: String) async -> DesktopItem? {
        guard canUseItems, !openingURLs.contains(item.url) else { return nil }
        guard let folderURL, containsSelection([item], in: folderURL) else {
            reportError(DesktopAccess.AccessError.changedItem.localizedDescription)
            return nil
        }
        isChangingFiles = true
        defer { isChangingFiles = false }
        invalidateOpenCompletion()
        do {
            let key = try await access.rename(item, to: name, in: folderURL, path: location.path)
            dismissError()
            await refresh()
            // The enumerated URL and a composed Korean filename can use different Unicode forms.
            return items.first { $0.fileIdentity == key.identity && $0.url.path == key.url.path }
        } catch {
            operationError = error.localizedDescription
            errorMessage = operationError
            return nil
        }
    }

    func moveToTrash(_ selection: [DesktopItem]) async {
        guard !selection.isEmpty, canUseItems else { return }
        guard !selection.contains(where: { openingURLs.contains($0.url) }) else { return }
        invalidateOpenCompletion()
        guard let folderURL, containsSelection(selection, in: folderURL) else {
            operationError = DesktopAccess.AccessError.changedItem.localizedDescription
            errorMessage = operationError
            return
        }
        isChangingFiles = true
        defer { isChangingFiles = false }
        do {
            try await access.moveToTrash(selection, in: folderURL, path: location.path)
            operationError = nil
        } catch {
            operationError = error.localizedDescription
        }
        await refresh()
    }

    func dragURLs(for selection: [DesktopItem]) -> [URL] {
        guard !selection.isEmpty, canUseItems else { return [] }
        guard let folderURL, let folderIdentity, folderIdentity == DesktopAccess.folderIdentity(at: folderURL),
              loadFolder != nil || access.validate(path: location.path, folder: folderURL),
              containsSelection(selection, in: folderURL, allowNested: true) else {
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

    func isNested(_ item: DesktopItem) -> Bool {
        !searchParents.isEmpty && searchParents[item.url.deletingLastPathComponent().path] != nil
    }

    func relativeParent(of item: DesktopItem) -> String? {
        guard !searchParents.isEmpty else { return nil }
        return searchParents[item.url.deletingLastPathComponent().path]?.map(\.name).joined(separator: " › ")
    }

    func parentLocation(of item: DesktopItem) -> FolderLocation? {
        guard let steps = searchParents[item.url.deletingLastPathComponent().path] else { return nil }
        return FolderLocation(favoriteID: location.favoriteID, path: location.path + steps)
    }

    private func containsSelection(_ selection: [DesktopItem], in folder: URL, allowNested: Bool = false) -> Bool {
        var current = Set(items.compactMap(\.selectionKey))
        var checked = Set<URL>()
        return selection.allSatisfy { item in
            guard let key = item.selectionKey, current.remove(key) != nil else { return false }
            if item.isChild(of: folder) { return true }
            let parent = item.url.deletingLastPathComponent()
            guard allowNested, let path = parentLocation(of: item)?.path else { return false }
            return !checked.insert(parent).inserted || access.validate(path: path, folder: parent)
        }
    }
}

extension DesktopStore {
    // Keep the original security scope alive after navigation. Recheck it once per batch.
    func attachmentValidator(for files: [DesktopItem]) -> (@MainActor (URL) -> Bool)? {
        guard !files.isEmpty, dragURLs(for: files).count == files.count,
              let folderURL, let folderIdentity else { return nil }
        let root = access.connectedFolderIdentity
        let temporaryID = location.favoriteID.flatMap { sessionFolders[$0]?.id }
        var paths = [String: [FolderStep]]()
        if !searchParents.isEmpty {
            for file in files where isNested(file) {
                paths[file.url.deletingLastPathComponent().path] = parentLocation(of: file)?.path
            }
        }
        return { [access, location, weak self] parent in
            guard let self, folderIdentity == DesktopAccess.folderIdentity(at: folderURL) else { return false }
            if let temporaryID, self.sessionFolders[temporaryID] == nil { return false }
            return self.loadFolder != nil || (access.connectedFolderIdentity == root
                && access.validate(path: paths[parent.path] ?? location.path, folder: parent))
        }
    }
}

extension DesktopStore {
    func pasteFiles(from board: NSPasteboard = .general) async {
        guard canUseItems, !isLoading, let folderURL else { return }
        guard let folderIdentity, folderIdentity == DesktopAccess.folderIdentity(at: folderURL),
              access.validate(path: location.path, folder: folderURL) else {
            reportError(DesktopAccess.AccessError.changedFolder.localizedDescription)
            return
        }
        isChangingFiles = true
        defer { isChangingFiles = false }
        invalidateOpenCompletion()
        do {
            let contents = try ClipboardFiles.read(board)
            try await access.paste(contents, in: folderURL, path: location.path)
            dismissError()
        } catch {
            reportError(error.localizedDescription, persist: true)
        }
        await refresh()
    }

    func copyImage(_ item: DesktopItem, to board: NSPasteboard = .general) async {
        guard !dragURLs(for: [item]).isEmpty else { return }
        let revision = board.changeCount
        do {
            let data = try await ClipboardFiles.imageContents(item)
            guard !dragURLs(for: [item]).isEmpty else { return }
            guard board.changeCount == revision else { throw ClipboardFiles.Problem.changed }
            board.clearContents()
            if board.setData(data, forType: .png) { dismissError() }
            else { reportError(String(localized: "Could not copy the selection.")) }
        } catch {
            reportError(error.localizedDescription)
        }
    }
}

extension DesktopStore {
    @discardableResult
    func performFileOperation(_ operation: FolderOperation, on files: [DesktopItem] = [],
                              from origin: FolderLocation? = nil, to destination: FolderLocation? = nil) async -> [FileSelectionKey] {
        guard canUseItems, !isLoading, !files.contains(where: { openingURLs.contains($0.url) }) else { return [] }
        let source = origin ?? location
        let target = destination ?? location
        if source == location && !files.isEmpty {
            guard let folderURL, files.allSatisfy({ $0.isChild(of: folderURL) }),
                  containsSelection(files, in: folderURL) else {
                reportError(DesktopAccess.AccessError.changedItem.localizedDescription)
                return []
            }
        }
        if let folderURL, target == location || (source == location && !files.isEmpty) {
            guard access.validate(path: location.path, folder: folderURL) else {
                reportError(DesktopAccess.AccessError.changedFolder.localizedDescription)
                return []
            }
        }
        isChangingFiles = true
        defer { isChangingFiles = false }
        invalidateOpenCompletion()
        let output = target.favoriteID == location.favoriteID ? access : connection(target.favoriteID)
        let input = source.favoriteID == location.favoriteID ? access : connection(source.favoriteID)
        var result: [FileSelectionKey] = []
        do {
            result = try await output.perform(operation, on: files, from: input,
                                              sourcePath: source.path, targetPath: target.path)
            dismissError()
        } catch {
            reportError(error.localizedDescription, persist: true)
        }
        await refresh()
        guard target == location, !result.isEmpty else { return result }
        // Directory listings can spell the same Korean filename with a different Unicode normalization.
        let listed = Dictionary(items.compactMap(\.selectionKey).map { ($0.url.path, $0) },
                                uniquingKeysWith: { first, _ in first })
        return result.map { key in
            guard let current = listed[key.url.path], current.identity == key.identity else { return key }
            return current
        }
    }
}

extension DesktopStore {
    var recentFolders: [FolderLocation] {
        var result: [FolderLocation] = []
        for place in backHistory.reversed() + forwardHistory.reversed() {
            guard place != location, !result.contains(place), !place.path.contains(where: \.isHidden),
                  place.favoriteID == nil || favorites.contains(where: { $0.id == place.favoriteID }) else { continue }
            result.append(place)
            if result.count == 8 { break }
        }
        return result
    }

    func title(for place: FolderLocation) -> String {
        let root = place.favoriteID.flatMap { id in favorites.first { $0.id == id }?.name ?? sessionFolders[id]?.name }
        return ([root ?? primaryName ?? String(localized: "Main Folder")] + place.path.map(\.name)).joined(separator: " › ")
    }

    func prepareFavoriteShortcut(_ id: String) -> Bool {
        guard canNavigate, favorites.contains(where: { $0.id == id }) else { return false }
        resetHiddenFiles()
        generation += 1
        isLoading = false
        resetHistory()
        location = FolderLocation(favoriteID: id)
        access = connection(id)
        settings = settingsForRoot(id)
        filter = FolderFilter()
        dismissError()
        apply(nil, includesModifiedDate: false)
        return true
    }
}

extension DesktopStore {
    func childLocation(for item: DesktopItem) -> FolderLocation? {
        guard item.isDirectory, let identity = item.fileIdentity else { return nil }
        var result = parentLocation(of: item) ?? location
        result.path.append(FolderStep(name: item.url.lastPathComponent, identity: identity, isHidden: item.isHidden))
        return result
    }

    func transferDestinations(excluding files: [DesktopItem]) -> [FolderLocation] {
        let excluded = Set(files.map(\.url))
        let roots = [FolderLocation()] + favorites.map { FolderLocation(favoriteID: $0.id) }
        return roots.filter { $0 != location } + subfolders.filter { !excluded.contains($0.url) }.compactMap(childLocation)
    }

    func finishProjection() async { await projection?.value }
}

extension DesktopStore {
    func rootIdentity(for destination: FolderLocation) -> String? {
        destination.favoriteID ?? access.primaryIdentity
    }
}
