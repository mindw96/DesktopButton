// Run via feature_smoke.sh with an isolated sandbox and temporary fixtures.
func requireFeatureTestApp(_ sourceURL: URL) throws {
    try require(AXIsProcessTrusted(), "Accessibility permission unavailable")
    try require(NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.loginwindow", "Mac locked")
    try requireStoreTestApp(sourceURL)
    try require(Bundle(url: sourceURL)?.bundleIdentifier == "com.onebutton.desktop.dragtest", "Use an isolated .dragtest bundle")
}

func runFolderChecks(root: URL, sourceURL: URL) throws {
    try requireFeatureTestApp(sourceURL)
    let files = FileManager.default
    let fixture = files.temporaryDirectory.appendingPathComponent("Folder-Test-\(UUID())", isDirectory: true)
    try files.createDirectory(at: fixture, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: fixture) }
    let suffix = UUID().uuidString.prefix(6)
    let primary = fixture.appendingPathComponent("Projects-\(suffix)", isDirectory: true)
    let child = primary.appendingPathComponent("Reports", isDirectory: true)
    let nested = child.appendingPathComponent("Drafts", isDirectory: true)
    let favorite = fixture.appendingPathComponent("Reference-\(suffix)", isDirectory: true)
    try files.createDirectory(at: nested, withIntermediateDirectories: true)
    try files.createDirectory(at: favorite, withIntermediateDirectories: false)
    let archive = child.appendingPathComponent("Archive", isDirectory: true)
    try files.createDirectory(at: archive, withIntermediateDirectories: false)
    try Data("Archive".utf8).write(to: archive.appendingPathComponent("old.txt"))
    let documents = ["Agenda.pdf", "Budget.xlsx", "Notes.txt", "Schedule.pdf"]
    for name in documents { try Data("Sample".utf8).write(to: child.appendingPathComponent(name)) }
    try Data("Draft".utf8).write(to: nested.appendingPathComponent("draft.txt"))
    try Data("Reference".utf8).write(to: favorite.appendingPathComponent("reference.txt"))
    try files.createDirectory(at: root, withIntermediateDirectories: true)

    var process = try launchDragApp(sourceURL, arguments: ["--ui-testing", "--reset-test-state"])
    defer { if !process.isTerminated { stopDragApp(process) } }
    var app = AXUIElementCreateApplication(process.processIdentifier)
    @discardableResult
    func checkFolder(_ folder: URL, containing name: String) throws -> AXUIElement {
        let id = "desktop.item." + name
        guard until(6, { identified(id, in: app) != nil }), let item = identified(id, in: app) else {
            screenshot(process.processIdentifier, to: root.appendingPathComponent("folder-failure.png"))
            throw SmokeFailure(description: "Expected \(name) in \(folder.lastPathComponent)")
        }
        try verifyFolderName(folder.lastPathComponent, in: app)
        return item
    }
    func checkPath(_ folders: [URL]) throws {
        for (depth, folder) in folders.enumerated() {
            let id = "desktop.path.\(depth)"
            try require(until(4) {
                guard let segment = identified(id, in: app) else { return false }
                return [kAXTitleAttribute, kAXValueAttribute, kAXDescriptionAttribute].contains {
                    (value(segment, $0) as? String)?.contains(folder.lastPathComponent) == true
                }
            }, "Expected \(folder.lastPathComponent) at \(id)")
        }
        try require(until(3) { identified("desktop.path.\(folders.count)", in: app) == nil },
                    "Path still contains a previous descendant")
    }
    func showSidebar() throws {
        if identified("desktop.primary", in: app) == nil {
            try press(identified("desktop.sidebar", in: app), "show sidebar")
        }
        try require(until(5) { identified("desktop.primary", in: app) != nil }, "Missing primary folder in sidebar")
    }

    try connectTestFolder(primary, source: process, sourceURL: sourceURL, sourceAX: app)
    let reports = try checkFolder(primary, containing: child.lastPathComponent)
    try showTestPanel(process, at: sourceURL, in: app)
    try require(identified("desktop.primary", in: app) == nil, "Fresh sidebar should be hidden")
    try require(NSWorkspace.shared.frontmostApplication?.processIdentifier == process.processIdentifier,
                "Folder test app lost focus before double-click")
    try doubleClickObserved(reports)
    let drafts = try checkFolder(child, containing: nested.lastPathComponent)
    screenshot(process.processIdentifier, to: root.appendingPathComponent("folder-child.png"))
    try press(drafts, "select nested folder")
    try key(36, to: process.processIdentifier)
    try checkFolder(nested, containing: "draft.txt")
    try checkPath([primary, child, nested])
    try press(identified("desktop.path.more", in: app), "show the earlier folders in the long path")
    try require(until(4) { labeled(fixture.lastPathComponent, in: app) != nil }, "Fixture ancestor missing from path menu")
    try press(labeled(fixture.lastPathComponent, in: app), "open the fixture from the path menu")
    try require(until(6) { labeled("접근 허용", in: app) != nil &&
        labeled(fixture.lastPathComponent, in: app) != nil }, "The path menu targeted the wrong ancestor")
    try press(labeled("취소", in: app), "cancel parent access from path menu")
    try checkFolder(nested, containing: "draft.txt")
    try checkPath([primary, child, nested])
    print("PASS: the long path menu targets the requested parent, Cancel preserves the nested location")
    try press(identified("desktop.path.0", in: app), "jump two levels to the connected folder")
    try checkFolder(primary, containing: child.lastPathComponent)
    try checkPath([primary])
    try press(identified("desktop.back", in: app), "back after path jump")
    try checkFolder(nested, containing: "draft.txt")
    try checkPath([primary, child, nested])
    print("PASS: path bar jumps to the connected folder and Back restores the full nested path")
    try press(identified("desktop.back", in: app), "back")
    try checkFolder(child, containing: nested.lastPathComponent)
    try press(identified("desktop.forward", in: app), "forward")
    try checkFolder(nested, containing: "draft.txt")
    try press(identified("desktop.up", in: app), "up")
    try checkFolder(child, containing: nested.lastPathComponent)
    print("PASS: double-click and Return navigate in place, Back, Forward and Up restore the expected contents")

    try key(33, to: process.processIdentifier, flags: .maskCommand) // ⌘[
    try checkFolder(nested, containing: "draft.txt")
    try key(30, to: process.processIdentifier, flags: .maskCommand) // ⌘]
    try checkFolder(child, containing: nested.lastPathComponent)
    try key(126, to: process.processIdentifier, flags: .maskCommand)
    try checkFolder(primary, containing: child.lastPathComponent)
    try key(1, to: process.processIdentifier, flags: [.maskControl, .maskCommand])
    try require(until(4) { identified("desktop.primary", in: app) != nil }, "Keyboard shortcut did not show sidebar")
    print("PASS: keyboard navigation and sidebar shortcuts")

    try connectTestFolder(favorite, source: process, sourceURL: sourceURL, sourceAX: app, favorite: true)
    try checkFolder(favorite, containing: "reference.txt")
    try checkPath([favorite])
    try showSidebar()
    screenshot(process.processIdentifier, to: root.appendingPathComponent("folder-sidebar.png"))
    try press(identified("desktop.primary", in: app), "switch to primary")
    try checkFolder(primary, containing: child.lastPathComponent)
    print("PASS: adding an independent favorite reopens the popover there and keeps the primary folder")

    func sidebarPress(_ suffix: String) throws {
        let id = "desktop." + suffix
        try require(until(4) { identified(id, in: app) != nil }, "Missing " + id)
        try press(identified(id, in: app), id)
    }
    func sort(_ option: String, label: String) throws {
        try sidebarPress("sort")
        func choice() -> AXUIElement? {
            identified("desktop.sort.\(option)", in: app) ?? labeled(label, in: app)
        }
        try require(until(4) { choice() != nil }, "Missing sort option " + option)
        try press(choice(), "sort by " + option)
        try require(until(4) {
            guard let sort = identified("desktop.sort", in: app) else { return false }
            return (value(sort, kAXValueAttribute) as? String)?.contains(label) == true
        }, "Sorting did not finish changing to " + option)
    }
    try sidebarPress("disclosure.Reports")
    try require(until(4) { identified("desktop.child.Drafts", in: app) != nil }, "Missing disclosed subfolder")
    try verifyFolderName(primary.lastPathComponent, in: app)
    let added = child.appendingPathComponent("Added", isDirectory: true)
    try files.createDirectory(at: added, withIntermediateDirectories: false)
    try sort("size", label: "크기")
    try require(until(4) { identified("desktop.child.Added", in: app) != nil },
                "Sorting collapsed the manually expanded branch or left stale data")
    try files.removeItem(at: added)
    try sidebarPress("refresh")
    try require(until(4) { identified("desktop.child.Added", in: app) == nil &&
        identified("desktop.child.Drafts", in: app) != nil }, "Refresh lost the expanded branch or retained the deleted child")
    try sort("name", label: "이름")
    try sidebarPress("favorite." + favorite.lastPathComponent)
    try checkFolder(favorite, containing: "reference.txt")
    try sidebarPress("primary")
    try checkFolder(primary, containing: child.lastPathComponent)
    try sidebarPress("disclosure.Reports")
    try require(until(4) { identified("desktop.child.Drafts", in: app) != nil },
                "Switching roots did not reset the expansion state")
    print("PASS: sorting and refreshing preserve expansion and update children, switching roots resets expansion")
    try sidebarPress("child.Drafts")
    try checkFolder(nested, containing: "draft.txt")
    try sidebarPress("child.Archive")
    try checkFolder(archive, containing: "old.txt")
    try files.createDirectory(at: added, withIntermediateDirectories: false)
    try sidebarPress("child.Reports")
    try checkFolder(child, containing: "Added")
    try require(until(4) { identified("desktop.child.Added", in: app) != nil },
                "An expanded branch did not pick up a new folder on entry")
    try files.removeItem(at: added)
    try sidebarPress("refresh")
    try require(until(4) { identified("desktop.child.Added", in: app) == nil &&
        identified("desktop.child.Archive", in: app) != nil }, "Refresh left stale branch contents")
    try checkFolder(child, containing: "Notes.txt")
    try sidebarPress("view.grid")
    let sorted = (documents + ["Archive", "Drafts"]).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    try verifyLayout(grid: true, itemNames: sorted, columns: 2, in: app)
    try sidebarPress("sidebar")
    try verifyLayout(grid: true, itemNames: sorted, columns: 3, in: app)
    try showSidebar()
    try verifyLayout(grid: true, itemNames: sorted, columns: 2, in: app)
    _ = try resizePopup(by: CGSize(width: 210, height: 40), in: app, pid: process.processIdentifier)
    try verifyLayout(grid: true, itemNames: sorted, columns: 3, in: app)
    screenshot(process.processIdentifier, to: root.appendingPathComponent("folder-tree.png"))
    try sidebarPress("child.Drafts")
    try checkFolder(nested, containing: "draft.txt")
    try checkPath([primary, child, nested])
    screenshot(process.processIdentifier, to: root.appendingPathComponent("folder-path.png"))
    try press(identified("desktop.path.1", in: app), "jump to Reports using its path segment")
    try checkFolder(child, containing: "Notes.txt")
    try checkPath([primary, child])
    print("PASS: the path follows sidebar navigation and opens an intermediate folder in grid view")
    try sidebarPress("disclosure.Reports")
    try require(until(4) { identified("desktop.child.Drafts", in: app) == nil }, "Branch did not collapse")
    try verifyFolderName(child.lastPathComponent, in: app)
    print("PASS: in-place disclosure, direct sibling switch, grid reflow with sidebar, resize and collapse")

    let second = fixture.appendingPathComponent("Second-\(suffix)", isDirectory: true)
    try files.createDirectory(at: second, withIntermediateDirectories: false)
    try Data("Second".utf8).write(to: second.appendingPathComponent("second.txt"))
    try connectTestFolder(second, source: process, sourceURL: sourceURL, sourceAX: app, favorite: true)
    try checkFolder(second, containing: "second.txt")
    let firstID = "desktop.favorite." + favorite.lastPathComponent
    let secondID = "desktop.favorite." + second.lastPathComponent
    func reordered() -> Bool {
        guard let first = identified(firstID, in: app), let next = identified(secondID, in: app),
              let a = try? observedFrame(first), let b = try? observedFrame(next) else { return false }
        return b.midY < a.midY
    }
    guard let first = identified(firstID, in: app), let next = identified(secondID, in: app) else {
        throw SmokeFailure(description: "Missing favorite drag rows")
    }
    let target = try observedFrame(next)
    try require(try observedFrame(first).midY < target.midY, "Second favorite was not appended")
    try require(NSWorkspace.shared.frontmostApplication?.processIdentifier == process.processIdentifier,
                "Folder test app lost focus before reordering favorites")
    try dragFile(first, to: CGPoint(x: target.midX, y: target.midY), sourcePID: process.processIdentifier)
    try require(until(4, reordered), "Dragging a favorite did not change the order")
    try checkFolder(second, containing: "second.txt")

    stopDragApp(process)
    try require(until(8) { process.isTerminated }, "Previous folder test session did not exit")
    try requireStoreTestApp(sourceURL)
    process = try launchDragApp(sourceURL, arguments: ["--ui-testing"])
    app = AXUIElementCreateApplication(process.processIdentifier)
    try showTestPanel(process, at: sourceURL, in: app)
    try checkFolder(primary, containing: child.lastPathComponent)
    try require(until(4) { identified("desktop.primary", in: app) != nil }, "Sidebar visibility was not restored")
    try require(until(4, reordered), "Favorite order was not restored after relaunch")
    print("PASS: dragging favorites preserves the active folder and persists across relaunch")
    try press(identified("desktop.favorite." + favorite.lastPathComponent, in: app), "open saved favorite")
    try checkFolder(favorite, containing: "reference.txt")
    print("PASS: relaunch restores both bookmarks and the sidebar opens the saved favorite")
    guard let saved = identified("desktop.favorite." + favorite.lastPathComponent, in: app) else {
        throw SmokeFailure(description: "Saved favorite disappeared")
    }
    try clickObserved(saved, flags: .maskControl)
    try require(until(4) { labeled("즐겨찾기에서 제거", in: app) != nil }, "Favorite removal action missing")
    try press(labeled("즐겨찾기에서 제거", in: app), "remove only the shortcut")
    try checkFolder(primary, containing: child.lastPathComponent)
    try require(until(4) { identified("desktop.favorite." + favorite.lastPathComponent, in: app) == nil },
                "Removed favorite is still visible")
    try require(try Data(contentsOf: favorite.appendingPathComponent("reference.txt")) == Data("Reference".utf8),
                "Removing the favorite changed a file")
    print("PASS: removing the active favorite returns to the main folder and preserves the file")

    func openParentPanel() throws {
        try sidebarPress("path.-1")
        try require(until(6) { labeled("접근 허용", in: app) != nil &&
            labeled(fixture.lastPathComponent, in: app) != nil }, "Parent picker did not target the fixture")
    }
    try openParentPanel()
    try press(labeled("취소", in: app), "cancel access to the fixture parent")
    try checkFolder(primary, containing: child.lastPathComponent)
    try checkPath([primary])
    try openParentPanel()
    try press(labeled("접근 허용", in: app), "grant session-only access to the fixture")
    try checkFolder(fixture, containing: primary.lastPathComponent)
    try require(identified("desktop.favorite." + fixture.lastPathComponent, in: app) == nil,
                "Parent navigation added a favorite")
    try sidebarPress("back")
    try checkFolder(primary, containing: child.lastPathComponent)
    try sidebarPress("path.-1")
    try checkFolder(fixture, containing: favorite.lastPathComponent)
    try sidebarPress("primary")
    try checkFolder(primary, containing: child.lastPathComponent)
    print("PASS: cancel preserves location, confirmed parent access is reusable without changing the main folder or favorites")
}

func runCommandChecks(root: URL, sourceURL: URL) throws {
    try requireFeatureTestApp(sourceURL)
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent("Command-Test-\(UUID())", isDirectory: true)
    try fm.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: folder) }
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    let image = NSImage(size: NSSize(width: 160, height: 120), flipped: false) { rect in
        NSColor.systemOrange.setFill()
        rect.fill()
        NSColor.systemIndigo.setFill()
        NSBezierPath(ovalIn: rect.insetBy(dx: 30, dy: 12)).fill()
        return true
    }
    guard let tiff = image.tiffRepresentation,
          let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
        throw SmokeFailure(description: "Could not create sample image")
    }
    try png.write(to: folder.appendingPathComponent("A.png"))
    let page = NSTextField(labelWithString: "Sample PDF")
    page.sizeToFit()
    try page.dataWithPDF(inside: page.bounds).write(to: folder.appendingPathComponent("B.pdf"))
    let process = try launchDragApp(sourceURL, arguments: ["--ui-testing", "--reset-test-state"])
    defer { stopDragApp(process) }
    let pid = process.processIdentifier
    let app = AXUIElementCreateApplication(pid)
    func window(_ id: String) -> AXUIElement? {
        children(app, kAXWindowsAttribute).first { value($0, kAXIdentifierAttribute) as? String == "desktop." + id + ".panel" }
    }
    func item(_ name: String) -> AXUIElement? { identified("desktop.item." + name, in: app) }
    func control(_ id: String) throws -> AXUIElement {
        try require(until(5) { identified("desktop." + id, in: app) != nil }, "Missing " + id)
        guard let result = identified("desktop." + id, in: app) else { throw SmokeFailure(description: "Missing " + id) }
        return result
    }
    try connectTestFolder(folder, source: process, sourceURL: sourceURL, sourceAX: app)
    try showTestPanel(process, at: sourceURL, in: app)
    try press(control("view.grid"), "grid")
    try clickObserved(control("item.A.png"))
    let added = folder.appendingPathComponent("C.txt")
    try Data("unchanged".utf8).write(to: added)
    try require(until(5) { item("C.txt") != nil }, "Automatic refresh missed insertion")
    try fm.removeItem(at: added)
    try require(until(5) { item("C.txt") == nil }, "Automatic refresh missed deletion")
    screenshot(pid, to: root.appendingPathComponent("file-grid.png"))
    try clickObserved(control("item.B.pdf"), flags: .maskCommand)
    try key(49, to: pid)
    try require(until(5) { window("preview") != nil }, "Space did not open Quick Look")
    func currentTitle() -> String? { window("preview").flatMap { value($0, kAXTitleAttribute) as? String } }
    try require(currentTitle() == "A.png", "Selection lost on live update")
    pumpRunLoop(0.7)
    screenshot(pid, to: root.appendingPathComponent("quick-look.png"))
    try key(124, to: pid)
    try require(until(4) { currentTitle() == "B.pdf" }, "Next preview missing")
    try key(49, to: pid)
    try require(until(6) { window("preview") == nil && item("A.png") != nil }, "Preview did not restore popover")
    print("PASS: grid, live add/remove with selection, Space opens and closes Quick Look, next PDF and popover restoration")
    try key(3, to: pid, flags: .maskCommand)
    let search = try control("search.field")
    pumpRunLoop(0.25)
    try key(49, to: pid)
    try require(until(3) { value(search, kAXValueAttribute) as? String == " " && window("preview") == nil },
                "Space was intercepted in search")
    try press(control("search.done"), "done")
    try clickObserved(control("item.A.png"))
    try clickObserved(control("item.A.png"), flags: .maskControl)
    for label in ["다음으로 열기", "복사", "경로 복사", "이름 변경…"] {
        try require(until(3) { labeled(label, in: app) != nil }, "Missing file action " + label)
    }
    try press(labeled("이름 변경…", in: app), "rename")
    let name = try control("rename.name")
    try require(AXUIElementSetAttributeValue(name, kAXValueAttribute as CFString, "New image.png" as CFString) == .success,
                "Could not type new name")
    try press(control("rename.confirm"), "confirm name")
    try require(until(4) { item("New image.png") != nil && item("A.png") == nil }, "Rename not reflected")
    try require(try Data(contentsOf: folder.appendingPathComponent("New image.png")) == png, "File contents changed")
    print("PASS: search accepts Space, file context menu, rename preserves bytes")
    try clickObserved(control("settings"))
    try require(until(4) { labeled("키보드 단축키…", in: app) != nil }, "Missing keyboard shortcut menu item")
    try press(labeled("키보드 단축키…", in: app), "shortcut settings")
    try require(until(4) { window("shortcut") != nil }, "Shortcut panel missing")
    try key(1, to: pid, flags: [.maskControl, .maskCommand])
    try require(until(3) { labeled("이 단축키는 사용할 수 없습니다. 다른 조합을 시도하세요.", in: app) != nil },
                "The built-in sidebar shortcut did not show a conflict")
    try key(26, to: pid, flags: [.maskControl, .maskAlternate, .maskCommand])
    try require(until(4) { labeled("⌃⌥⌘7", in: app) != nil }, "Shortcut capture failed")
    try key(53, to: pid)
    try require(until(5) { window("shortcut") == nil && item("New image.png") != nil }, "Cancel did not restore popover")
    print("PASS: keyboard shortcut recorder capture and cancel")

    try Data("Open With".utf8).write(to: added)
    try clickObserved(control("item.C.txt"), flags: .maskControl)
    guard let openWith = labeled("다음으로 열기", in: app),
          let editor = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit") else {
        throw SmokeFailure(description: "Open With or TextEdit missing")
    }
    try hoverObserved(openWith)
    func textEdit() -> AXUIElement? { identified("desktop.open-with." + editor.lastPathComponent, in: app) }
    try require(until(4) { textEdit() != nil }, "TextEdit missing in Open With")
    try press(textEdit(), "open temp file in TextEdit")
    try closeDragFixtureDocument(added)
    print("PASS: Open With launches the selected editor for the test document")

    try showTestPanel(process, at: sourceURL, in: app)
    try press(control("view.list"), "list for scroll test")
    for i in 1...300 {
        try Data().write(to: folder.appendingPathComponent(String(format: "D%03d.txt", i)))
    }
    try require(until(6) { labeled("303개 항목", in: app) != nil }, "Large list did not refresh")
    try clickObserved(control("item.B.pdf"))
    for _ in 0..<19 {
        try key(125, to: pid)
        pumpRunLoop(0.06)
    }
    let anchor = try control("item.D017.txt")
    guard let scroll = find(contentRoots(app), matching: { value($0, kAXRoleAttribute) as? String == kAXScrollAreaRole }) else {
        throw SmokeFailure(description: "List viewport missing")
    }
    let viewport = try observedFrame(scroll)
    let before = try observedFrame(anchor)
    try require(viewport.contains(CGPoint(x: before.midX, y: before.midY)), "List did not scroll to the selection")
    try Data().write(to: folder.appendingPathComponent("Z-last.txt"))
    try require(until(6) { labeled("304개 항목", in: app) != nil }, "Live refresh lost a change")
    pumpRunLoop(0.4)
    let after = try observedFrame(control("item.D017.txt"))
    try require(abs(after.midY - before.midY) < 2, "Live refresh reset scroll position")
    print("PASS: live refresh keeps the visible row in place in a 300+ item folder")
}

func runFeatureChecks(root: URL, sourceURL: URL, receiverURL: URL) throws {
    try requireFeatureTestApp(sourceURL)
    try requireSandboxed(receiverURL, readOnly: true)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Folder-Test-\(UUID())", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let report = folder.appendingPathComponent("notes.PDF")
    let photo = folder.appendingPathComponent("image.png")
    let data = Data("Test document".utf8)
    try data.write(to: report)
    try Data("Filter by extension".utf8).write(to: photo)
    let receiver = try launchDragApp(receiverURL, arguments: ["--probe", report.path])
    defer { stopDragApp(receiver) }
    let target = AXUIElementCreateApplication(receiver.processIdentifier)
    try require(until(6) { receiveState(target)?["preflightDenied"] as? Bool == true }, "Receiver can already read files")
    let process = try launchDragApp(sourceURL, arguments: ["--ui-testing", "--reset-test-state", "--generated-photo"])
    defer { if !process.isTerminated { stopDragApp(process) } }
    pumpRunLoop(3)
    process.activate(options: [])
    pumpRunLoop(1)
    let app = AXUIElementCreateApplication(process.processIdentifier)
    try connectTestFolder(folder, source: process, sourceURL: sourceURL, sourceAX: app)
    pumpRunLoop(0.6)
    try showTestPanel(process, at: sourceURL, in: app)
    func get(_ suffix: String) throws -> AXUIElement {
        let id = "desktop." + suffix
        guard until(5, { identified(id, in: app) != nil }), let element = identified(id, in: app)
        else {
            screenshot(process.processIdentifier, to: root.appendingPathComponent("failure.png"))
            throw SmokeFailure(description: "Missing \(suffix)")
        }
        return element
    }
    func click(_ suffix: String) throws {
        let element = try get(suffix)
        try clickObserved(element)
        pumpRunLoop(0.3)
    }
    func checkHidden(_ suffix: String) throws {
        try require(until(4) { identified("desktop." + suffix, in: app) == nil }, "Still present: \(suffix)")
    }
    func checkShare(_ enabled: Bool, label: String = "공유…") throws {
        try require(until(4) {
            guard let button = identified("desktop.share", in: app) else { return false }
            return value(button, kAXEnabledAttribute) as? Bool == enabled &&
                [kAXDescriptionAttribute, kAXHelpAttribute, kAXTitleAttribute].contains {
                    value(button, $0) as? String == label
                }
        }, "Unexpected Share state, expected \(label) enabled=\(enabled)")
    }
    let file = "item." + report.lastPathComponent
    let image = "item." + photo.lastPathComponent
    _ = try get(file)
    _ = try get(image)
    try checkShare(false)
    let photoButton = try observedFrame(get("photos"))
    try press(try get(image), "select temporary image")
    try checkShare(true)
    try require(try observedFrame(get("photos")) == photoButton, "Share displaced Photos")
    try key(3, to: process.processIdentifier, flags: .maskCommand) // ⌘F
    try press(try get("filter.pdf"), "limit search to PDFs")
    try checkHidden(image)
    try checkShare(false)
    try click("search.field")
    try key(36, to: process.processIdentifier)
    pumpRunLoop(0.4)
    try checkShare(false)
    screenshot(process.processIdentifier, to: root.appendingPathComponent("keyboard-focus.png"))
    try click(file)
    try checkShare(true)
    try click("filter.today")
    _ = try get(file)
    try press(try get("filter.all"), "show all types modified today")
    _ = try get(image)
    try click("search.field")
    let query = try get("search.field")
    try require(AXUIElementSetAttributeValue(query, kAXValueAttribute as CFString, "Notes" as CFString) == .success, "Cannot set query")
    try checkHidden(image)
    _ = try get(file)
    try key(3, to: process.processIdentifier, flags: .maskCommand)
    pumpRunLoop(0.4)
    try require(value(try get("search.field"), kAXValueAttribute) as? String == "Notes",
                "Repeated ⌘F lost the active query")
    screenshot(process.processIdentifier, to: root.appendingPathComponent("search.png"))
    try key(53, to: process.processIdentifier)
    _ = try get(image)
    _ = try get("search.field")
    try key(53, to: process.processIdentifier)
    try checkHidden("search.field")
    print("PASS: PDF, Today, filename search, hidden selection, repeat ⌘F, two-stage Esc")
    try clickObserved(try get(file), flags: .maskCommand)
    try checkShare(false)
    try click("photos")
    try press(try get("photos.all"), "pick generated photo on its own")
    func assertPhotoAlone(_ message: String) throws {
        let handle = try get("attachments.drag")
        try require([kAXDescriptionAttribute, kAXValueAttribute, kAXTitleAttribute].contains {
            (value(handle, $0) as? String)?.contains("1개 함께 드래그") == true
        }, message)
    }
    try assertPhotoAlone("Expected one photo before typing")
    try showTestPanel(process, at: sourceURL, in: app)
    try checkShare(true, label: "첨부 항목 1개 공유…")
    try key(3, to: process.processIdentifier, flags: .maskCommand)
    try click("filter.pdf")
    try checkHidden(image)
    try click("search.field")
    try key(36, to: process.processIdentifier)
    pumpRunLoop(0.4)
    try assertPhotoAlone("Return added a file to a photo-only selection")
    try click("attachments.clear")
    try click("search.done")
    _ = try get(image)
    print("PASS: Return leaves the photo-only batch unchanged")
    try click(file)
    try click("photos")
    let all = try get("photos.all")
    try press(all, "pick generated photo")
    let handle = try get("attachments.drag")
    try showTestPanel(process, at: sourceURL, in: app)
    try checkShare(true, label: "첨부 항목 2개 모두 공유…")
    try checkHidden("trash")
    pumpRunLoop(0.8)
    screenshot(process.processIdentifier, to: root.appendingPathComponent("tray.png"))
    guard let zone = identified("fixture.dropzone", in: target) else { throw SmokeFailure(description: "Missing destination") }
    let frame = try observedFrame(zone)
    let point = CGPoint(x: frame.minX + 48, y: frame.midY)
    let start = try observedFrame(handle)
    func hit(_ position: CGPoint, pid: pid_t) -> Bool {
        var element: AXUIElement?
        var actual: pid_t = -1
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(position.x), Float(position.y), &element) == .success,
              let element, AXUIElementGetPid(element, &actual) == .success else { return false }
        return actual == pid
    }
    try require(hit(point, pid: receiver.processIdentifier) && hit(CGPoint(x: start.midX, y: start.midY), pid: process.processIdentifier),
                "Drop source or destination is obscured")
    try dragFile(handle, to: point, sourcePID: process.processIdentifier)
    try require(until(6) { (receiveState(target)?["drops"] as? [[String: Any]])?.count == 2 }, "Mixed drop not delivered")
    guard let state = receiveState(target), let drops = state["drops"] as? [[String: Any]],
          let masks = state["sourceMasks"] as? [UInt] else { throw SmokeFailure(description: "Receiver unreadable") }
    try require(masks == [NSDragOperation.copy.rawValue] && drops[0]["sha256"] as? String == hash(data)
                  && (drops[1]["name"] as? String)?.hasSuffix(".png") == true && (drops[1]["byteCount"] as? Int ?? 0) > 0,
                "Wrong order, contents or operation")
    try JSONSerialization.data(withJSONObject: state, options: [.prettyPrinted, .sortedKeys])
        .write(to: root.appendingPathComponent("mixed.json"))
    print("PASS: PDF and generated photo delivered together in order in a single copy-only drop")
    pumpRunLoop(1)
    try showTestPanel(process, at: sourceURL, in: app)
    try press(labeled("첨부 모음에서 notes.PDF 빼기", in: app), "remove the PDF from attachments")
    try assertPhotoAlone("Removing a file also removed the photo")
    try checkShare(true, label: "첨부 항목 1개 공유…")
    try click("attachments.clear")
    try checkHidden("attachments.drag")
    try checkShare(false)
    _ = try get("trash")
    try require(try Data(contentsOf: report) == data, "Original changed")
    print("PASS: clearing attachments preserves original and restores Trash")
    try showTestPanel(process, at: sourceURL, in: app)
    let pid = process.processIdentifier
    let before = try observedWindowFrame(pid)
    let grip = try observedFrame(get("resize"))
    let startGrip = CGPoint(x: grip.midX, y: grip.midY)
    let dx: CGFloat = grip.midX < before.midX ? 40 : -40
    try dragBlank(from: startGrip, to: CGPoint(x: startGrip.x + dx, y: startGrip.y - 60)) { move in
        try require(try observedWindowFrame(pid).height < before.height - 20, "Resize produced no preview")
        try require(NSWorkspace.shared.frontmostApplication?.processIdentifier == pid, "Resize lost focus")
        try key(53, to: pid)
        try require(until(6) { (try? observedWindowFrame(pid).size) == before.size }, "Esc did not revert the preview during drag")
        try move(CGPoint(x: startGrip.x + dx, y: startGrip.y - 80))
    }
    let restored = until(3) { (try? observedWindowFrame(pid).size) == before.size }
    try require(restored, "Esc didn't restore the panel size: \(before.size) -> \(String(describing: try? observedWindowFrame(pid).size))")
    print("PASS: Esc during resize restores the panel and ignores further movement")
    if CommandLine.arguments.contains("--check-photo-window") {
        stopDragApp(process)
        try require(until(8) { NSRunningApplication.runningApplications(withBundleIdentifier: "com.onebutton.desktop.dragtest").isEmpty },
                    "Previous test session did not exit")
        try checkSystemPicker(sourceURL)
    }
}

// Exercise only window presentation and cancellation. Never enumerate Photos results or choose a recipient.
func checkSystemPicker(_ url: URL) throws {
    try requireStoreTestApp(url)
    let process = try launchDragApp(url, arguments: ["--ui-testing"])
    defer { stopDragApp(process) }
    process.activate(options: [])
    pumpRunLoop(1)
    let app = AXUIElementCreateApplication(process.processIdentifier)
    try showTestPanel(process, at: url, in: app)
    let fileID = "desktop.item.notes.PDF"
    try require(until(7) { identified(fileID, in: app) != nil }, "Folder did not reopen")
    try press(identified(fileID, in: app), "select temp file")
    try require(until(5) {
        guard let button = identified("desktop.share", in: app) else { return false }
        return value(button, kAXEnabledAttribute) as? Bool == true
    }, "No active share control on selected file")
    func selectedPDF() -> Bool {
        guard var item = identified(fileID, in: app) else { return false }
        for _ in 0..<4 {
            if value(item, kAXSelectedAttribute) as? Bool == true { return true }
            guard let parent = elementValue(item, kAXParentAttribute) else { break }
            item = parent
        }
        return false
    }
    try press(identified("desktop.search", in: app), "start search")
    try require(until(4) { identified("desktop.filter.pdf", in: app) != nil }, "PDF filter missing")
    try press(identified("desktop.filter.pdf", in: app), "limit results to PDF")
    func restored() -> Bool {
        selectedPDF() && identified("desktop.filter.pdf", in: app) != nil &&
            identified("desktop.item.image.png", in: app) == nil && identified("desktop.share", in: app) != nil &&
            identified("desktop.trash", in: app) != nil && identified("desktop.attachments.clear", in: app) == nil
    }
    try require(until(5, restored), "Missing selection before opening Photos")
    func pickerWindow() -> AXUIElement? {
        children(app, kAXWindowsAttribute).first {
            value($0, kAXIdentifierAttribute) as? String == "desktop.photos.panel"
                || value($0, kAXTitleAttribute) as? String == "사진에서 추가"
        }
    }
    for useCancel in [false, true] {
        pumpRunLoop(0.5)
        try press(identified("desktop.photos", in: app), "open photo sources")
        try require(until(4) { identified("desktop.photos.all", in: app) != nil }, "No Photos action")
        try press(identified("desktop.photos.all", in: app), "system picker")
        guard until(8, { pickerWindow() != nil }), let panel = pickerWindow() else {
            throw SmokeFailure(description: "Photos panel did not appear")
        }
        func cancelButton() -> AXUIElement? {
            find([panel], maxDepth: 6) { element in
                guard value(element, kAXRoleAttribute) as? String == kAXButtonRole else { return false }
                return [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].contains {
                    ["취소", "Cancel"].contains(value(element, $0) as? String ?? "")
                }
            }
        }
        try require(until(10) { cancelButton() != nil }, "Photos UI did not finish loading")
        let frame = try observedFrame(panel)
        try require(frame.width >= 400 && frame.height >= 360, "Photos panel collapsed to its placeholder size")
        try press(useCancel ? cancelButton() : elementValue(panel, kAXCloseButtonAttribute), "dismiss picker")
        try require(until(6) { pickerWindow() == nil }, "Photo picker still visible")
        try require(until(8, restored), "Popover, filter or original selection missing after dismissing Photos")
        print("PASS: Photos \(useCancel ? "Cancel" : "window close") restored the same PDF, filter and empty tray")
    }
}

setbuf(stdout, nil)
do {
    let args = CommandLine.arguments
    try require(args.count == 4 || (args.count == 5 && args[3] != "--check-folders" && args[4] == "--check-photo-window"),
                "usage: feature_smoke.sh RESULT_DIRECTORY TEST_APP ( --check-folders | --check-commands | RECEIVER [--check-photo-window] )")
    let root = URL(fileURLWithPath: args[1])
    let sourceURL = URL(fileURLWithPath: args[2])
    if args[3] == "--check-commands" {
        try runCommandChecks(root: root, sourceURL: sourceURL)
    } else if args[3] == "--check-folders" {
        try runFolderChecks(root: root, sourceURL: sourceURL)
    } else {
        try runFeatureChecks(root: root, sourceURL: sourceURL, receiverURL: URL(fileURLWithPath: args[3]))
    }
} catch {
    fputs("FAIL: \(error)\n", stderr)
    exit(1)
}
