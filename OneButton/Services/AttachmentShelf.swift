import Combine
import Darwin
import Foundation

/// Explicit attachments are independent of the selection in the open folder.
@MainActor
final class AttachmentShelf: ObservableObject {
    @Published private(set) var files: [DesktopItem] = []
    @Published private(set) var invalid: Set<FileSelectionKey> = []
    private struct Batch {
        var keys: Set<FileSelectionKey>
        let validateFolder: @MainActor () -> Bool
    }
    private var batches: [Batch] = []
    private let store: DesktopStore
    private let unavailable = String(localized: "Remove unavailable attachments and add them again.")

    init(store: DesktopStore) {
        self.store = store
    }

    @discardableResult
    func add(_ selection: [DesktopItem]) -> Bool {
        var seen = Set<FileSelectionKey>()
        let unique = selection.filter { item in
            guard let key = item.selectionKey else { return true } // The store rejects incomplete selections.
            return seen.insert(key).inserted
        }
        guard let validate = store.attachmentValidator(for: unique) else { return false }
        let existing = Set(files.map(\.url))
        let additions = unique.filter { !existing.contains($0.url) }
        if additions.count != unique.count, validatedURLs() == nil { return false }
        guard !additions.isEmpty else { return !unique.isEmpty }
        let keys = Set(additions.compactMap(\.selectionKey))
        guard keys.count == additions.count, keys.allSatisfy(Self.isOriginal) else {
            store.reportError(String(localized: "Only files and folders can be added to attachments."))
            return false
        }
        for (parent, group) in Dictionary(grouping: keys, by: { $0.url.deletingLastPathComponent() }) {
            batches.append(Batch(keys: Set(group), validateFolder: { validate(parent) }))
        }
        files.append(contentsOf: additions)
        return true
    }

    func remove(_ item: DesktopItem) {
        guard let key = item.selectionKey,
              let index = batches.firstIndex(where: { $0.keys.contains(key) }) else { return }
        batches[index].keys.remove(key)
        if batches[index].keys.isEmpty { batches.remove(at: index) }
        files.removeAll { $0.selectionKey == key }
        invalid.remove(key)
        dismissResolvedError()
    }

    func clear() {
        batches.removeAll()
        files.removeAll()
        invalid.removeAll()
        dismissResolvedError()
    }

    func validatedURLs() -> [URL]? {
        var problems = Set<FileSelectionKey>()
        for batch in batches {
            guard batch.validateFolder() else {
                problems.formUnion(batch.keys)
                continue
            }
            for key in batch.keys where !Self.isOriginal(key) || !FileManager.default.isReadableFile(atPath: key.url.path) {
                problems.insert(key)
            }
        }
        if invalid != problems { invalid = problems }
        guard problems.isEmpty else {
            store.reportError(unavailable)
            return nil
        }
        dismissResolvedError()
        return files.map(\.url)
    }

    // A link's own identity says nothing about the target another app would open later.
    private nonisolated static func isOriginal(_ key: FileSelectionKey) -> Bool {
        var info = stat()
        guard lstat(key.url.path, &info) == 0, FileIdentity(info) == key.identity else { return false }
        let kind = info.st_mode & S_IFMT
        return kind == S_IFREG || kind == S_IFDIR
    }

    private func dismissResolvedError() {
        if invalid.isEmpty, store.errorMessage == unavailable { store.dismissError() }
    }
}
