import Foundation

/// Keeps the identity of every traversed parent so a namesake cannot inherit a search result.
struct SearchListing: Sendable {
    var snapshot: DesktopSnapshot
    var parents = [String: [FolderStep]]()
    var incomplete = false

    @concurrent
    static func build(_ base: DesktopSnapshot, sort: DesktopSort, dates: Bool, hidden: Bool,
                      filter: FolderFilter) async throws -> SearchListing {
        var listing = SearchListing(snapshot: base)
        if filter.includeSubfolders {
            guard let identity = DesktopAccess.folderIdentity(at: base.url) else { throw DesktopAccess.AccessError.changedFolder }
            let rootIdentity = FileIdentity(base.url, followingSymlinks: true)
            var newlyHidden = Set<URL>()
            // Breadth-first over the growing snapshot. Packages and symlinks are never followed.
            var index = 0
            while index < listing.snapshot.items.count {
                try Task.checkCancellation()
                let folder = listing.snapshot.items[index]
                index += 1
                guard folder.isDirectory, let key = folder.selectionKey else { continue }
                let parent = listing.parents[folder.url.deletingLastPathComponent().path] ?? []
                // A mounted ancestor must not turn a subtree search into a cycle.
                guard key.identity != rootIdentity, !parent.contains(where: { $0.identity == key.identity }) else {
                    listing.incomplete = true
                    continue
                }
                do {
                    // A folder can become hidden after its parent was enumerated. Use a fresh
                    // URL so visibility and the steps used to clear hidden rows stay in sync.
                    let current = URL(fileURLWithPath: folder.url.path, isDirectory: true)
                    let isHidden = try folder.isHidden || current.resourceValues(forKeys: [.isHiddenKey]).isHidden == true
                    if isHidden && !hidden {
                        newlyHidden.insert(folder.url)
                        continue
                    }
                    if isHidden { listing.snapshot.items[index - 1].isHidden = true }
                    let path = parent + [FolderStep(name: folder.url.lastPathComponent, identity: key.identity, isHidden: isHidden)]
                    let contents = try await DesktopAccess.snapshot(of: base.url, identity: identity, sort: sort,
                                                                    includeModifiedDate: dates, path: path, includeHidden: hidden)
                    // Directory enumeration can spell /var as /private/var. The snapshot has
                    // already verified the directory identities before and after reading it.
                    guard contents.url.path == folder.url.path ||
                          contents.url.standardizedFileURL.path == folder.url.standardizedFileURL.path else {
                        throw DesktopAccess.AccessError.changedFolder
                    }
                    listing.parents[folder.url.path] = path
                    listing.snapshot.items.append(contentsOf: contents.items)
                } catch is CancellationError { throw CancellationError() }
                catch { listing.incomplete = true }
            }
            if !newlyHidden.isEmpty { listing.snapshot.items.removeAll { newlyHidden.contains($0.url) } }
        }
        // Fetch tags once when a tag query starts. Further edits reuse this snapshot.
        if filter.usesTags && sort != .tags {
            for index in listing.snapshot.items.indices {
                try Task.checkCancellation()
                let url = listing.snapshot.items[index].url
                listing.snapshot.items[index].tags = (try? url.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
            }
        }
        return listing
    }
}
