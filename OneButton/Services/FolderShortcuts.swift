import AppIntents
import Foundation

/// A shortcut can run before the menu bar controller has installed its status item.
/// Only the latest requested view is relevant when the popup first appears.
@MainActor
final class FolderShortcutRouter {
    static let shared = FolderShortcutRouter()

    private var handler: ((FolderFilter, String?) -> Void)?
    private var pending: (FolderFilter, String?)?

    func install(_ handler: @escaping (FolderFilter, String?) -> Void) {
        self.handler = handler
        if let pending {
            self.pending = nil
            handler(pending.0, pending.1)
        }
    }

    func request(_ filter: FolderFilter, favoriteID: String? = nil) {
        guard let handler else {
            pending = (filter, favoriteID)
            return
        }
        handler(filter, favoriteID)
    }
}

// Keep the metadata directly on each intent for Xcode's App Intents extractor.
// openAppWhenRun supports the deployment target before IntentModes arrived.
struct ShowConnectedFolderIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Connected Folder"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
    static let openAppWhenRun = true
    @available(macOS 26, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    static let filter = FolderFilter()

    @MainActor
    func perform() async throws -> some IntentResult {
        FolderShortcutRouter.shared.request(Self.filter)
        return .result()
    }
}

struct ShowImagesModifiedTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Images Modified Today"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
    static let openAppWhenRun = true
    @available(macOS 26, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    static let filter = FolderFilter(kind: .images, modifiedToday: true)

    @MainActor
    func perform() async throws -> some IntentResult {
        FolderShortcutRouter.shared.request(Self.filter)
        return .result()
    }
}

struct ShowPDFsIntent: AppIntent {
    static let title: LocalizedStringResource = "Show PDFs"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
    static let openAppWhenRun = true
    @available(macOS 26, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    static let filter = FolderFilter(kind: .pdf)

    @MainActor
    func perform() async throws -> some IntentResult {
        FolderShortcutRouter.shared.request(Self.filter)
        return .result()
    }
}

struct ShortcutFavorite: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Favorite Folder"
    static let defaultQuery = FavoriteQuery()
    let id: String
    let name: String
    let parent: String
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(parent)")
    }

    struct FavoriteQuery: EntityStringQuery {
        @MainActor
        func suggestedEntities() async throws -> [ShortcutFavorite] {
            DesktopAccess(defaults: .standard).favorites.map {
                ShortcutFavorite(id: $0.id, name: $0.name,
                                 parent: URL(fileURLWithPath: $0.path).deletingLastPathComponent().lastPathComponent)
            }
        }

        func entities(for identifiers: [String]) async throws -> [ShortcutFavorite] {
            try await suggestedEntities().filter { identifiers.contains($0.id) }
        }

        func entities(matching string: String) async throws -> [ShortcutFavorite] {
            try await suggestedEntities().filter { $0.name.localizedStandardContains(string) }
        }
    }
}

struct ShowFavoriteIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Favorite Folder"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
    static let openAppWhenRun = true
    @available(macOS 26, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @Parameter(title: "Favorite Folder") var favorite: ShortcutFavorite

    @MainActor
    func perform() async throws -> some IntentResult {
        FolderShortcutRouter.shared.request(FolderFilter(), favoriteID: favorite.id)
        return .result()
    }
}

struct ShowRecentlyAddedIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Recently Added Files"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
    static let openAppWhenRun = true
    @available(macOS 26, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }
    static let filter = FolderFilter(date: .recentlyAdded)

    @MainActor
    func perform() async throws -> some IntentResult {
        FolderShortcutRouter.shared.request(Self.filter)
        return .result()
    }
}

struct FolderShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ShowConnectedFolderIntent(),
            phrases: ["Show my folder in \(.applicationName)"],
            shortTitle: "Show Connected Folder",
            systemImageName: "folder"
        )
        AppShortcut(
            intent: ShowImagesModifiedTodayIntent(),
            phrases: ["Show images modified today in \(.applicationName)"],
            shortTitle: "Show Images Modified Today",
            systemImageName: "photo.on.rectangle"
        )
        AppShortcut(
            intent: ShowPDFsIntent(),
            phrases: ["Show PDFs in \(.applicationName)"],
            shortTitle: "Show PDFs",
            systemImageName: "doc.text"
        )
        AppShortcut(
            intent: ShowFavoriteIntent(),
            phrases: ["Open \(\.$favorite) in \(.applicationName)"],
            shortTitle: "Show Favorite Folder",
            systemImageName: "star"
        )
        AppShortcut(
            intent: ShowRecentlyAddedIntent(),
            phrases: ["Show recently added files in \(.applicationName)"],
            shortTitle: "Show Recently Added Files",
            systemImageName: "clock"
        )
    }
}
