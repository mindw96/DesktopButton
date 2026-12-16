import Foundation
import UniformTypeIdentifiers

struct FolderFilter: Equatable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case all, images, pdf, folders
    }

    var query = ""
    var kind: Kind = .all
    var modifiedToday = false

    private var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isActive: Bool { kind != .all || modifiedToday || !searchText.isEmpty }

    // Project the already sorted snapshot. No per-keystroke filesystem or content reads.
    func applying(to items: [DesktopItem], now: Date = Date(), calendar: Calendar = .current) -> [DesktopItem] {
        let text = searchText
        guard kind != .all || modifiedToday || !text.isEmpty else { return items }
        let day = modifiedToday ? calendar.dateInterval(of: .day, for: now) : nil
        var imageTypes = [String: Bool]()
        return items.filter { item in
            if modifiedToday {
                guard let day, let date = item.modifiedDate, date >= day.start, date < day.end else { return false }
            }
            switch kind {
            case .all:
                break
            case .folders:
                guard item.isDirectory else { return false }
            case .pdf:
                guard !item.isDirectory, item.url.pathExtension.lowercased() == "pdf" else { return false }
            case .images:
                let ext = item.url.pathExtension.lowercased()
                guard !item.isDirectory, !ext.isEmpty else { return false }
                if imageTypes[ext] == nil {
                    imageTypes[ext] = UTType(filenameExtension: ext)?.conforms(to: .image) == true
                }
                guard imageTypes[ext] == true else { return false }
            }
            // Finder's display name may be localized or omit the extension.
            if text.isEmpty || item.name.localizedStandardContains(text) { return true }
            let filename = item.url.lastPathComponent
            return filename != item.name && filename.localizedStandardContains(text)
        }
    }
}
