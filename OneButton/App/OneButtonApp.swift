import AppIntents
import Combine
import SwiftUI

@main
struct OneButtonApp: App {
    @NSApplicationDelegateAdaptor(MenuBarController.self) private var controller

    var body: some Scene {
        Settings { EmptyView() }
    }
}

@MainActor
final class MenuBarController: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem?
    private var fallbackAnchor: NSPanel?
    private let popover = NSPopover()
    private var store: DesktopStore!
    private var session: MenuSession!
    #if !APP_STORE
    private var updateController: UpdateController!
    private var updateReminderObservation: AnyCancellable?
    #endif
    private var loginItemController: LoginItemController!
    private var dockIconController: DockIconController!
    private var popoverSize: PopoverSize!
    private var sizeObservation: AnyCancellable?
    private var pinObservation: AnyCancellable?
    private var favoritesObservation: AnyCancellable?
    private var restoreWindow: (() -> Void)?
    private var closingForPanel = false
    private var outsideClickMonitor: Any?
    private var folderObservation: AnyCancellable?
    private let monitor = FolderMonitor()

    func applicationDidFinishLaunching(_ notification: Notification) {
        var defaults = UserDefaults.standard
        var allowsSystemServices = true
        #if DEBUG
        let isUITesting = ProcessInfo.processInfo.arguments.contains("--ui-testing")
        let isRunningUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        allowsSystemServices = !isUITesting && !isRunningUnitTests
        if isUITesting {
            let suite = "OneButton.UITests"
            defaults = UserDefaults(suiteName: suite)!
            if ProcessInfo.processInfo.arguments.contains("--reset-test-state") {
                defaults.removePersistentDomain(forName: suite)
            }
        }
        #endif
        store = DesktopStore(defaults: defaults)
        session = MenuSession(store: store)
        session.picker.willPresent = { [weak self] in
            guard let self, self.popover.isShown else { return }
            self.closingForPanel = true
            self.popover.close()
        }
        session.reopen = { [weak self] in self?.showPopover() }
        session.picker.didDismiss = session.reopen
        session.preview.willPresent = session.picker.willPresent
        session.preview.didDismiss = session.reopen
        session.preview.shouldRestoreAfterOpen = { [weak self] in
            guard let self else { return false }
            if self.session.isPinned { return true }
            self.store.resetHiddenFiles()
            return false
        }
        session.shortcut.willPresent = session.picker.willPresent
        session.shortcut.didDismiss = session.reopen
        popoverSize = PopoverSize(defaults: defaults)
        loginItemController = LoginItemController(allowsChanges: allowsSystemServices)
        dockIconController = DockIconController(defaults: defaults)
        #if !APP_STORE
        updateController = UpdateController(isEnabled: allowsSystemServices)
        updateController.onWillPresentUpdate = { [weak self] in
            self?.popover.performClose(nil)
        }
        #endif
        pinObservation = session.$isPinned.removeDuplicates().sink { [weak self] pinned in
            self?.applyPin(pinned)
        }
        popover.animates = false
        popover.delegate = self
        #if APP_STORE
        let menu = DesktopMenuView(
            store: store, session: session,
            loginItemController: loginItemController,
            dockIconController: dockIconController,
            popoverSize: popoverSize,
            defaults: defaults
        ) { [weak self] in
            self?.popover.performClose(nil)
        }
        #else
        let menu = DesktopMenuView(
            store: store, session: session,
            updateController: updateController,
            loginItemController: loginItemController,
            dockIconController: dockIconController,
            popoverSize: popoverSize,
            defaults: defaults
        ) { [weak self] in
            self?.popover.performClose(nil)
        }
        #endif
        // The popover owns its size. SwiftUI's previous intrinsic bounds can otherwise
        // clamp each update to the preceding drag sample, including an Esc rollback.
        let host = NSHostingController(rootView: menu)
        host.sizingOptions = []
        let container = NSViewController()
        let receiver = FolderDropView(store: store, session: session)
        container.view = receiver
        container.addChild(host)
        receiver.frame.size = popoverSize.size
        host.view.frame = receiver.bounds
        host.view.autoresizingMask = [.width, .height]
        receiver.addSubview(host.view)
        popover.contentViewController = container
        popover.contentSize = popoverSize.size
        sizeObservation = popoverSize.$size
            .receive(on: DispatchQueue.main)
            .sink { [weak self] size in
                guard let self, self.popoverSize.size == size else { return }
                self.popover.contentSize = size
            }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "OneButton"
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "folder", accessibilityDescription: String(localized: "Folder In Bar — Folder"))
            button.image?.isTemplate = true
            button.toolTip = String(localized: "Folder In Bar — Open Connected Folder")
            button.setAccessibilityLabel(String(localized: "Folder In Bar — Folder"))
            #if DEBUG
            if isUITesting {
                let label = "Folder In Bar — UI Test \(ProcessInfo.processInfo.processIdentifier)"
                button.setAccessibilityLabel(label)
                button.image?.accessibilityDescription = label
                button.toolTip = label
                button.setAccessibilityIdentifier(label)
            }
            #endif
            button.target = self
            button.action = #selector(togglePopover)
            button.addSubview(FolderDropView(store: store, session: session, button: button) { [weak self] in
                self?.showPopover()
            })
        }
        statusItem = item
        if allowsSystemServices {
            favoritesObservation = store.$favorites.removeDuplicates().sink { _ in
                FolderShortcuts.updateAppShortcutParameters()
            }
            session.shortcut.start(defaults: defaults, onConflict: { [weak self] message in
                self?.store.reportError(message, persist: true)
            }) { [weak self] in
                guard let self else { return }
                if !self.popover.isShown { NSApp.activate(ignoringOtherApps: true) }
                self.togglePopover(nil)
            }
        }
        FolderShortcutRouter.shared.install { [weak self] filter, favoriteID in
            guard let self, self.store.canNavigate, !self.session.bringPanelForward() else { return }
            if let favoriteID {
                guard self.store.prepareFavoriteShortcut(favoriteID) else {
                    self.store.reportError(String(localized: "Folder Unavailable"), persist: true)
                    self.showPopover()
                    return
                }
                self.session.resetSearch()
            } else {
                self.session.prepareShortcut(filter)
            }
            NSApp.activate(ignoringOtherApps: true)
            if self.popover.isShown {
                self.session.apply(filter, refresh: true)
                self.popover.contentViewController?.view.window?.makeKey()
            } else {
                self.showPopover()
            }
        }
        #if !APP_STORE
        updateReminderObservation = updateController.$availableUpdateVersion.sink { [weak item] version in
            guard let button = item?.button else { return }
            let label = version.map { String(localized: "Folder In Bar \($0) Update Available") }
                ?? String(localized: "Folder In Bar — Folder")
            button.image = NSImage(systemSymbolName: version == nil ? "folder" : "arrow.down.circle",
                                   accessibilityDescription: label)
            button.image?.isTemplate = true
            button.toolTip = version.map { String(localized: "Folder In Bar \($0) Update Available") }
                ?? String(localized: "Folder In Bar — Open Connected Folder")
            button.setAccessibilityLabel(label)
        }
        if allowsSystemServices {
            AppNameMigration.runIfNeeded(defaults: defaults, loginItem: loginItemController)
        }
        #endif
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard !store.isChoosingFolder, !session.bringPanelForward(), !popover.isShown else { return }
        if let button = statusItem?.button, let window = button.window, !window.frame.isEmpty {
            fitPopover(to: button.window?.screen)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
        // A hidden menu bar item can have zero height. Dock and shortcut opens still need an anchor.
        guard !popover.isShown,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        else { return }
        let visible = screen.visibleFrame
        let panel = NSPanel(contentRect: NSRect(x: visible.midX, y: visible.maxY - 2, width: 1, height: 1),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        guard let anchor = panel.contentView else { return }
        fallbackAnchor = panel
        panel.orderFrontRegardless()
        fitPopover(to: screen)
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
        if !popover.isShown { removeFallbackAnchor() }
    }

    private func removeFallbackAnchor() {
        fallbackAnchor?.orderOut(nil)
        fallbackAnchor = nil
    }

    private func fitPopover(to screen: NSScreen?) {
        guard let screen, let button = fallbackAnchor?.contentView ?? statusItem?.button, let window = button.window else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = screen.visibleFrame
        popoverSize.fit(in: CGSize(width: visible.width - 24, height: visible.height - 60),
                        fromLeadingEdge: anchor.midX >= visible.midX)
    }

    @objc private func popoverScreenChanged(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        fitPopover(to: window.screen)
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if popover.isShown { fitPopover(to: popover.contentViewController?.view.window?.screen) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPopover()
        return false
    }

    private func applyPin(_ pinned: Bool) {
        popover.behavior = pinned ? .applicationDefined : .transient
        restoreWindow?()
        restoreWindow = nil
        guard popover.isShown else { return }
        if pinned {
            stopOutsideClickMonitor()
            guard let window = popover.contentViewController?.view.window else { return }
            let level = window.level
            let hides = window.hidesOnDeactivate
            restoreWindow = { [weak window] in
                window?.level = level
                window?.hidesOnDeactivate = hides
            }
            window.hidesOnDeactivate = false
            if level.rawValue < NSWindow.Level.floating.rawValue { window.level = .floating }
            return
        }
        // A native menu can leave transient dismissal inactive after returning to the popover.
        if outsideClickMonitor == nil {
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] _ in
                guard let self, !self.session.isPinned else { return }
                self.popover.performClose(nil)
            }
        }
    }

    func popoverDidShow(_ notification: Notification) {
        applyPin(session.isPinned)
        loginItemController.refresh()
        if let window = popover.contentViewController?.view.window {
            NotificationCenter.default.addObserver(self, selector: #selector(popoverScreenChanged(_:)),
                                                   name: NSWindow.didChangeScreenNotification, object: window)
            // Keep the popover available above other apps' fullscreen windows after Dock policy changes.
            window.collectionBehavior.subtract([.moveToActiveSpace, .primary, .auxiliary,
                                                .fullScreenPrimary, .fullScreenNone])
            window.collectionBehavior.formUnion([.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary])
            window.makeKey()
        }
        folderObservation = store.$folderURL.removeDuplicates().sink { [weak self] folder in
            self?.monitor.watch(folder) { [weak self] in
                guard let self, self.popover.isShown else { return true }
                guard NSEvent.pressedMouseButtons == 0, RunLoop.main.currentMode != .eventTracking,
                      self.store.canUseItems, !self.store.isLoading, self.store.openingURLs.isEmpty else { return false }
                Task { [weak self] in
                    guard let self, self.popover.isShown, self.store.folderURL == folder else { return }
                    await self.store.refresh(passive: true)
                }
                return true
            }
        }
        session.apply(session.filter, refresh: true)
        NotificationCenter.default.addObserver(self, selector: #selector(dayChanged),
                                               name: .NSCalendarDayChanged, object: nil)
    }

    @objc private func dayChanged() {
        if session.filter.usesDates { session.apply(session.filter, refresh: true) }
    }

    func popoverShouldDetach(_ popover: NSPopover) -> Bool { session.isPinned }

    func popoverDidDetach(_ popover: NSPopover) {
        // Ordering out a fallback anchor here can close the newly detached window.
        applyPin(true)
    }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        // A transient popover may handle Escape before the grip's responder sees it.
        if let event = NSApp.currentEvent, event.type == .keyDown, event.keyCode == 53,
           popoverSize.finishDrag(commit: false) { return false }
        return true
    }

    func popoverDidClose(_ notification: Notification) {
        removeFallbackAnchor()
        folderObservation = nil
        monitor.stop()
        store.invalidateOpenCompletion()
        popoverSize.finishDrag(commit: false)
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeScreenNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: .NSCalendarDayChanged, object: nil)
        restoreWindow?()
        restoreWindow = nil
        if !closingForPanel {
            session.transfer = nil
            if session.isPinned { session.isPinned = false }
            store.resetHiddenFiles()
        }
        closingForPanel = false
        stopOutsideClickMonitor()
    }

    private func stopOutsideClickMonitor() {
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        loginItemController?.refresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopOutsideClickMonitor()
        monitor.stop()
        session?.shortcut.stop()
        session?.shelf.clear()
        session?.photos.clear()
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
    }
}
