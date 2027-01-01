import SwiftUI

extension DesktopItem {
    // Use only the metadata fetched for sorting, including when the folder is on a remote volume.
    func detail(for sort: DesktopSort) -> String? {
        let date: Date?
        switch sort {
        case .name: return nil
        case .size: return size.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) }
        case .kind: return kind
        case .tags: return tags.isEmpty ? nil : tags.joined(separator: ", ")
        case .application: return applicationName
        case .lastUsed: date = lastUsedDate
        case .modified: date = modifiedDate
        case .added: date = addedDate
        case .created: date = createdDate
        }
        guard let date else { return nil }
        return Calendar.current.isDateInToday(date)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(date: .numeric, time: .omitted)
    }
}

struct FileTotal: Equatable {
    var bytes: Int64 = 0
    var unavailable = 0

    @concurrent
    static func measure(_ items: [DesktopItem]) async throws -> Self {
        var total = Self()
        for item in items {
            try Task.checkCancellation()
            var info = stat()
            guard !item.isDirectory, lstat(item.url.path, &info) == 0,
                  info.st_mode & S_IFMT == S_IFREG, item.fileIdentity == FileIdentity(info),
                  info.st_size >= 0, info.st_size <= Int64.max - total.bytes else {
                total.unavailable += 1
                continue
            }
            total.bytes += info.st_size
        }
        return total
    }

    func label(count: Int) -> String {
        guard unavailable < count else { return "—" }
        let size = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        return unavailable == 0 ? size : String(localized: "\(size) + \(unavailable) unknown")
    }
}

struct FileSizeLabel: View {
    let items: [DesktopItem]
    let revision: Int
    @State private var label = ""

    private struct Request: Equatable {
        let keys: [FileSelectionKey]
        let revision: Int
    }

    var body: some View {
        Text(verbatim: label)
            .lineLimit(1)
            .truncationMode(.tail)
            .help(label)
            .task(id: Request(keys: items.compactMap(\.selectionKey), revision: revision)) {
                label = ""
                do {
                    // Avoid touching every intermediate selection during a marquee drag.
                    try await Task.sleep(for: .milliseconds(90))
                    let total = try await FileTotal.measure(items)
                    try Task.checkCancellation()
                    label = total.label(count: items.count)
                } catch is CancellationError { return }
                catch { label = "—" }
            }
    }
}
