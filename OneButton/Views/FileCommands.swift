import AppKit

enum FileCommand: Equatable {
    case open, openWith(URL?), preview, addToShelf, copy, copyImage, copyPath, rename
    case duplicate, compress, transfer(FolderLocation), showParent, download

    @MainActor
    static func menu(for files: [DesktopItem], store: DesktopStore, perform: @escaping (FileCommand) -> Void) -> NSMenu {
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
        let add = ActionItem(String(localized: "Add to Attachments"), key: "b") { perform(.addToShelf) }
        add.setAccessibilityIdentifier("desktop.attachments.add")
        menu.addItem(add)
        menu.addItem(ActionItem(String(localized: "Copy"), key: "c") { perform(.copy) })
        if files.count == 1, let file = files.first, ClipboardFiles.canCopyImage(file) {
            menu.addItem(ActionItem(String(localized: "Copy Image")) { perform(.copyImage) })
        }
        let path = ActionItem(String(localized: "Copy Path"), key: "c") { perform(.copyPath) }
        path.keyEquivalentModifierMask = [.command, .option]
        menu.addItem(path)
        if files.count == 1, let item = files.first, item.isDownloadPending {
            menu.addItem(ActionItem(String(localized: "Download Now")) { perform(.download) })
        }
        if files.contains(where: store.isNested) {
            if files.count == 1 {
                let parent = ActionItem(String(localized: "Show Containing Folder")) { perform(.showParent) }
                parent.setAccessibilityIdentifier("desktop.show-parent")
                menu.addItem(parent)
            }
        } else {
            if files.count == 1 {
                menu.addItem(ActionItem(String(localized: "Rename…")) { perform(.rename) })
            }
            menu.addItem(ActionItem(String(localized: "Duplicate"), key: "d") { perform(.duplicate) })
            menu.addItem(ActionItem(String(localized: "Compress to ZIP")) { perform(.compress) })
            let targets = store.transferDestinations(excluding: files)
            if !targets.isEmpty {
                let title = String(localized: "Copy or Move To")
                let submenu = NSMenu(title: title)
                for target in targets {
                    submenu.addItem(ActionItem(store.title(for: target)) { perform(.transfer(target)) })
                }
                menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = submenu
            }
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
