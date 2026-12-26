import AppKit

enum FileCommand: Equatable {
    case open, openWith(URL?), preview, copy, copyPath, rename

    @MainActor
    static func menu(for files: [DesktopItem], perform: @escaping (FileCommand) -> Void) -> NSMenu {
        let menu = NSMenu()
        if files.count == 1, let item = files.first {
            menu.addItem(ActionItem(String(localized: "Open")) { perform(.open) })
            if !item.isDirectory {
                let applications = NSMenu(title: String(localized: "Open With"))
                let workspace = NSWorkspace.shared
                let preferred = workspace.urlForApplication(toOpen: item.url)
                let handlers = workspace.urlsForApplications(toOpen: item.url)
                let candidates = [preferred].compactMap { $0 } + handlers.filter { $0 != preferred }
                for app in candidates {
                    let name = FileManager.default.displayName(atPath: app.path)
                    let title = app == preferred ? String(localized: "\(name) (default)") : name
                    let choice = ActionItem(title) { perform(.openWith(app)) }
                    choice.setAccessibilityIdentifier("desktop.open-with.\(app.lastPathComponent)")
                    choice.toolTip = app.path
                    applications.addItem(choice)
                }
                if !candidates.isEmpty { applications.addItem(.separator()) }
                applications.addItem(ActionItem(String(localized: "Other…")) { perform(.openWith(nil)) })
                menu.addItem(withTitle: applications.title, action: nil, keyEquivalent: "").submenu = applications
            }
        }
        menu.addItem(ActionItem(String(localized: "Quick Look")) { perform(.preview) })
        menu.addItem(.separator())
        menu.addItem(ActionItem(String(localized: "Copy"), key: "c") { perform(.copy) })
        let path = ActionItem(String(localized: "Copy Path"), key: "c") { perform(.copyPath) }
        path.keyEquivalentModifierMask = [.command, .option]
        menu.addItem(path)
        if files.count == 1 {
            menu.addItem(ActionItem(String(localized: "Rename…")) { perform(.rename) })
        }
        menu.addItem(.separator())
        return menu
    }

    @MainActor
    static func copy(_ urls: [URL], pathsOnly: Bool, to pasteboard: NSPasteboard = .general) -> Bool {
        guard !urls.isEmpty else { return false }
        pasteboard.clearContents()
        if pathsOnly { return pasteboard.setString(urls.map(\.path).joined(separator: "\n"), forType: .string) }
        return pasteboard.writeObjects(urls as [NSURL])
    }
}

private final class ActionItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, key: String = "", run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(performAction), keyEquivalent: key)
        target = self
    }

    required init(coder: NSCoder) {
        run = {}
        super.init(coder: coder)
    }
    @objc private func performAction() { run() }
}
