import AppIntents
import Foundation

/// A shortcut can run before the menu bar controller has installed its status item.
/// Only the latest requested view is relevant when the popup first appears.
@MainActor
final class FolderShortcutRouter {
    static let shared = FolderShortcutRouter()

    private var handler: ((FolderFilter) -> Void)?
    private var pending: FolderFilter?

    func install(_ handler: @escaping (FolderFilter) -> Void) {
        self.handler = handler
        if let pending {
            self.pending = nil
            handler(pending)
        }
    }

    func request(_ filter: FolderFilter) {
        guard let handler else {
            pending = filter
            return
        }
        handler(filter)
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
    }
}
