import Foundation
import UniformTypeIdentifiers

struct FolderFilter: Equatable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case all, images, pdf, folders, documents, videos, archives

        private func matches(extension ext: String) -> Bool {
            let type = UTType(filenameExtension: ext)
            switch self {
            case .all: return true
            case .folders: return false
            case .images: return type?.conforms(to: .image) == true
            case .pdf: return ext == "pdf"
            case .documents:
                return ["doc", "docx", "xls", "xlsx", "ppt", "pptx", "key", "pages", "numbers", "odt", "ods", "odp", "md"].contains(ext)
                    || [.text, .pdf, .spreadsheet, .presentation].contains { type?.conforms(to: $0) == true }
            case .videos: return type?.conforms(to: .movie) == true || ["mkv", "webm"].contains(ext)
            case .archives: return type?.conforms(to: .archive) == true || ["rar", "7z", "tar", "gz", "xz"].contains(ext)
            }
        }

        func accepts(_ item: DesktopItem, cache: inout [String: Bool]) -> Bool {
            if self == .all { return true }
            if item.isDirectory { return self == .folders }
            let ext = item.url.pathExtension.lowercased()
            guard self != .folders, !ext.isEmpty else { return false }
            if let match = cache[ext] { return match }
            let result = matches(extension: ext)
            cache[ext] = result
            return result
        }
    }

    enum DateRange: String, CaseIterable, Sendable {
        case any, today, week, month, recentlyAdded

        var days: Int {
            switch self {
            case .any: return 0
            case .today: return 1
            case .week, .recentlyAdded: return 7
            case .month: return 30
            }
        }
    }

    var query: String
    var kind: Kind
    var date: DateRange
    var includeSubfolders: Bool

    init(query: String = "", kind: Kind = .all, modifiedToday: Bool = false,
         date: DateRange = .any, includeSubfolders: Bool = false) {
        self.query = query
        self.kind = kind
        self.date = modifiedToday ? .today : date
        self.includeSubfolders = includeSubfolders
    }

    var modifiedToday: Bool {
        get { date == .today }
        set { date = newValue ? .today : .any }
    }

    private var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var usesDates: Bool { date != .any }
    var usesTags: Bool { searchText.lowercased().hasPrefix("tag:") }
    var isActive: Bool { includeSubfolders || kind != .all || usesDates || !searchText.isEmpty }

    // Project the already sorted snapshot. No per-keystroke filesystem or content reads.
    func applying(to items: [DesktopItem], now: Date = Date(), calendar: Calendar = .current) -> [DesktopItem] {
        let text = searchText
        guard kind != .all || usesDates || !text.isEmpty else { return items }
        let tag = usesTags
        let ext = text.lowercased().hasPrefix("ext:")
        let value = text.dropFirst(4).trimmingCharacters(in: .whitespaces)
        let day = usesDates ? calendar.dateInterval(of: .day, for: now) : nil
        // The start of today can be 01:00 after a midnight DST transition.
        // Compute the first day, then use that day's own local start.
        let start = day.flatMap { calendar.date(byAdding: .day, value: 1 - date.days, to: $0.start) }
            .map { calendar.startOfDay(for: $0) }
        var matches = [String: Bool]()
        return items.filter { item in
            if usesDates {
                let timestamp = date == .recentlyAdded ? item.addedDate : item.modifiedDate
                guard let start, let day, let timestamp, timestamp >= start, timestamp < day.end else { return false }
            }
            guard kind.accepts(item, cache: &matches) else { return false }
            if tag { return item.tags.contains { value.isEmpty || $0.localizedStandardContains(value) } }
            if ext { return !item.isDirectory && item.url.pathExtension.caseInsensitiveCompare(value) == .orderedSame }
            // Finder's display name may be localized or omit the extension.
            if text.isEmpty || item.name.localizedStandardContains(text) { return true }
            let filename = item.url.lastPathComponent
            return filename != item.name && filename.localizedStandardContains(text)
        }
    }
}
