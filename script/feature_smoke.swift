// Run via feature_smoke.sh with an isolated sandbox and temporary fixtures.
func requireFeatureTestApp(_ sourceURL: URL) throws {
    try require(AXIsProcessTrusted(), "Accessibility permission unavailable")
    try require(NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.loginwindow", "Mac locked")
    try requireStoreTestApp(sourceURL)
    try require(Bundle(url: sourceURL)?.bundleIdentifier == "com.onebutton.desktop.dragtest", "Use an isolated .dragtest bundle")
}

// macOS exposes the title and the asynchronously loaded subtitle as one AX title.
func previewShows(_ title: String?, _ filename: String) -> Bool {
    title == filename || title?.hasPrefix(filename + " – ") == true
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
    try press(identified("desktop.item.reference.txt", in: app), "select favorite file")
    try key(11, to: process.processIdentifier, flags: .maskCommand) // ⌘B
    try require(until(5) { identified("desktop.attachments.drag", in: app) != nil }, "File-only tray missing")
    try key(18, to: process.processIdentifier, flags: .maskCommand) // ⌘1
    try checkFolder(primary, containing: child.lastPathComponent)
    try doubleClickObserved(checkFolder(primary, containing: child.lastPathComponent))
    try press(checkFolder(child, containing: "Notes.txt"), "select second file")
    func trayCount(_ count: Int) -> Bool {
        guard let handle = identified("desktop.attachments.drag", in: app) else { return false }
        return [kAXDescriptionAttribute, kAXTitleAttribute, kAXValueAttribute].contains {
            (value(handle, $0) as? String)?.contains("\(count)개 함께 드래그") == true
        }
    }
    try require(trayCount(1), "Incidental selection leaked into attachments")
    guard let token = identified("desktop.attachment.reference.txt", in: app) else {
        throw SmokeFailure(description: "Missing staged reference")
    }
    try clickObserved(token)
    try require(until(4) {
        guard let trash = identified("desktop.trash", in: app) else { return false }
        return value(trash, kAXEnabledAttribute) as? Bool == false
    }, "Tray focus left the selected file available to Trash")
    try press(checkFolder(child, containing: "Notes.txt"), "reselect second file")
    try key(11, to: process.processIdentifier, flags: .maskCommand)
    try require(until(5) { trayCount(2) }, "Could not stage from two folders")
    func previewTitle() -> String? {
        let window = children(app, kAXWindowsAttribute).first {
            value($0, kAXIdentifierAttribute) as? String == "desktop.preview.panel"
        }
        return window.flatMap { value($0, kAXTitleAttribute) as? String }
    }
    try key(49, to: process.processIdentifier)
    try require(until(5) { previewShows(previewTitle(), "Notes.txt") }, "Preview did not start at the newly staged item")
    try key(123, to: process.processIdentifier)
    try require(until(5) { previewShows(previewTitle(), "reference.txt") }, "Could not preview a file in a different root")
    try key(53, to: process.processIdentifier)
    try require(until(5) { previewTitle() == nil && trayCount(2) }, "Preview lost the staged files")
    try key(19, to: process.processIdentifier, flags: .maskCommand) // ⌘2
    try checkFolder(favorite, containing: "reference.txt")
    try require(trayCount(2), "Favorite shortcut cleared the tray")
    screenshot(process.processIdentifier, to: root.appendingPathComponent("cross-folder.png"))
    try press(identified("desktop.attachments.clear", in: app), "clear attachments")
    try require(until(4) { identified("desktop.attachments.drag", in: app) == nil }, "Tray did not clear")
    print("PASS: numeric folder shortcuts, staging, focus, cross-folder Quick Look, restore and clear")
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

func runSearchChecks(root: URL, sourceURL: URL) throws {
    try requireFeatureTestApp(sourceURL)
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent("Search-Test-\(UUID())", isDirectory: true)
    let draft = folder.appendingPathComponent("Reports/Drafts", isDirectory: true)
    try fm.createDirectory(at: draft, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: folder) }
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    for name in ["7-notes.txt", "Archive.zip", "Movie.mov", "Old.txt", "Reports/Drafts/Result.txt"] {
        try Data(name.utf8).write(to: folder.appendingPathComponent(name))
    }
    try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-14 * 86400)],
                         ofItemAtPath: folder.appendingPathComponent("Old.txt").path)
    let process = try launchDragApp(sourceURL, arguments: ["--ui-testing", "--reset-test-state"])
    defer { stopDragApp(process) }
    let pid = process.processIdentifier
    let app = AXUIElementCreateApplication(pid)
    func get(_ id: String) throws -> AXUIElement {
        guard until(5, { identified("desktop." + id, in: app) != nil }),
              let element = identified("desktop." + id, in: app) else {
            screenshot(pid, to: root.appendingPathComponent("search-failure.png"))
            throw SmokeFailure(description: "Missing " + id)
        }
        return element
    }
    func has(_ name: String) -> Bool { identified("desktop.item." + name, in: app) != nil }
    func selected(_ name: String) -> Bool {
        guard var element = identified("desktop.item." + name, in: app) else { return false }
        for _ in 0..<4 {
            if value(element, kAXSelectedAttribute) as? Bool == true { return true }
            guard let parent = elementValue(element, kAXParentAttribute) else { break }
            element = parent
        }
        return false
    }
    func choose(_ id: String, _ label: String) throws {
        try press(get("search.options"), "search options")
        func option() -> AXUIElement? {
            identified("desktop.filter." + id, in: app) ?? labeled(label, in: app)
        }
        try require(until(4) { option() != nil }, "Search option missing: " + id)
        try press(option(), "filter " + id)
        pumpRunLoop(0.35)
    }
    try connectTestFolder(folder, source: process, sourceURL: sourceURL, sourceAX: app)
    try showTestPanel(process, at: sourceURL, in: app)
    try clickObserved(get("item.Old.txt"))
    try require(until(4) { selected("Old.txt") }, "Initial selection missing")
    try key(26, to: pid) // 7
    try require(until(4) { selected("7-notes.txt") && !selected("Old.txt") }, "Type-ahead did not move selection")
    print("PASS: file-pane type-ahead moves selection without opening the file")

    try key(3, to: pid, flags: .maskCommand)
    _ = try get("search.field")
    try choose("archives", "압축 파일")
    try require(until(4) { has("Archive.zip") && !has("Movie.mov") && !has("Old.txt") }, "Archive filter failed")
    try choose("videos", "동영상")
    try require(until(4) { has("Movie.mov") && !has("Archive.zip") }, "Video filter failed")
    try choose("documents", "문서")
    try require(until(4) { has("Old.txt") && has("7-notes.txt") && !has("Movie.mov") }, "Document filter failed")
    try choose("week", "최근 7일")
    try require(until(4) { has("7-notes.txt") && !has("Old.txt") }, "Week filter failed")
    try choose("month", "최근 30일")
    try require(until(4) { has("Old.txt") && !has("Result.txt") }, "Month or shallow search failed")
    print("PASS: archive, video, document, seven-day and thirty-day filters")
    try choose("subfolders", "하위 폴더 포함")
    _ = try get("item.Result.txt")
    let query = try get("search.field")
    try require(AXUIElementSetAttributeValue(query, kAXValueAttribute as CFString, "Result" as CFString) == .success,
                "Could not set nested query")
    try require(until(5) { has("Result.txt") && !has("7-notes.txt") }, "Nested query did not narrow results")
    try clickObserved(get("item.Result.txt"))
    let share = try get("share")
    try require(until(4) { selected("Result.txt") && value(share, kAXEnabledAttribute) as? Bool == true },
                "Nested result did not enable sharing")
    screenshot(pid, to: root.appendingPathComponent("nested.png"))
    try clickObserved(get("item.Result.txt"), flags: .maskControl)
    try press(get("show-parent"), "show containing folder")
    try verifyFolderName("Drafts", in: app)
    try require(until(4) { identified("desktop.search.field", in: app) == nil }, "Search field remained open")
    try require(until(4) { selected("Result.txt") }, "Containing folder did not restore the nested selection")
    print("PASS: combined recursive name and date search, selected nested result, containing folder reveal")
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
    try Data("temporary".utf8).write(to: folder.appendingPathComponent(".hidden.txt"))
    try key(47, to: pid, flags: [.maskCommand, .maskShift])
    try require(until(6) { item(".hidden.txt") != nil }, "Hidden item did not appear")
    try press(control("pin"), "pin panel")
    try require(until(4) { labeled("고정 해제", in: app) != nil }, "Window did not pin")
    let header = try observedFrame(control("folder.name"))
    let panel = try observedWindowFrame(pid)
    let point = CGPoint(x: panel.midX, y: panel.minY + 4)
    try require(hit(point, pid: pid), "Top edge is not visible")
    try dragBlank(from: point, to: CGPoint(x: point.x - 95, y: point.y + 72))
    try require(until(3) {
        guard let label = identified("desktop.folder.name", in: app), let moved = try? observedFrame(label) else { return false }
        return moved.minY > header.minY + 40
    }, "Pinned window stayed attached after dragging the header")
    print("PASS: dragging the pinned header detaches the window")
    try key(53, to: pid)
    try require(until(5) { item("A.png") == nil }, "Esc did not dismiss pinned panel")
    try showTestPanel(process, at: sourceURL, in: app)
    _ = try control("item.A.png")
    try require(item(".hidden.txt") == nil && labeled("창 고정", in: app) != nil, "Pin or hidden items survived dismissal")
    print("PASS: pin and temporary hidden items reset on close")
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
    try require(previewShows(currentTitle(), "A.png"), "Selection lost on live update")
    try require(until(4) { currentTitle()?.contains("160 × 120 px") == true }, "Image dimensions missing in Quick Look")
    for action in ["open", "share"] {
        let button = try control("preview." + action)
        try require(value(button, kAXEnabledAttribute) as? Bool == true, "Quick Look action disabled: " + action)
    }
    print("PASS: Quick Look exposes Open in Default App and Share without selecting an external service")
    pumpRunLoop(0.7)
    screenshot(pid, to: root.appendingPathComponent("quick-look.png"))
    try key(124, to: pid)
    try require(until(4) { previewShows(currentTitle(), "B.pdf") }, "Next preview missing")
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
    for label in ["다음으로 열기", "첨부 모음에 담기", "복사", "이미지 복사", "경로 복사", "이름 변경…"] {
        try require(until(3) { labeled(label, in: app) != nil }, "Missing file action " + label)
    }
    try press(labeled("이름 변경…", in: app), "rename")
    let name = try control("rename.name")
    try require(until(3) {
        value(name, kAXSelectedTextAttribute) as? String == "A"
    }, "Rename should initially select the filename without .png")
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
    func textEdit() -> AXUIElement? {
        let id = "desktop.open-with." + editor.lastPathComponent
        return find([openWith]) { value($0, kAXIdentifierAttribute) as? String == id } ?? identified(id, in: app)
    }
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

func hit(_ position: CGPoint, pid: pid_t) -> Bool {
    var element: AXUIElement?
    var actual: pid_t = -1
    guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(position.x), Float(position.y), &element) == .success,
          let element, AXUIElementGetPid(element, &actual) == .success else { return false }
    return actual == pid
}

func runManagementChecks(root: URL, sourceURL: URL) throws {
    try requireFeatureTestApp(sourceURL)
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent("Management-Test-\(UUID())", isDirectory: true)
    try fm.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: folder) }
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    let original = folder.appendingPathComponent("A.txt")
    let duplicate = folder.appendingPathComponent("A 2.txt")
    let target = folder.appendingPathComponent("Sorted", isDirectory: true)
    let bytes = Data("Sample text for Folder In Bar".utf8)
    try bytes.write(to: original)
    let process = try launchDragApp(sourceURL, arguments: ["--ui-testing", "--reset-test-state"])
    defer { stopDragApp(process) }
    let pid = process.processIdentifier
    let app = AXUIElementCreateApplication(pid)
    func get(_ id: String) throws -> AXUIElement {
        guard until(5, { identified("desktop." + id, in: app) != nil }),
              let element = identified("desktop." + id, in: app) else {
            screenshot(pid, to: root.appendingPathComponent("management-failure.png"))
            throw SmokeFailure(description: "Missing " + id)
        }
        return element
    }
    try connectTestFolder(folder, source: process, sourceURL: sourceURL, sourceAX: app)
    try showTestPanel(process, at: sourceURL, in: app)
    try clickObserved(get("item.A.txt"))
    try key(2, to: pid, flags: .maskCommand)
    _ = try get("item.A 2.txt")
    try require(try Data(contentsOf: duplicate) == bytes, "Duplicate did not preserve file contents")
    print("PASS: ⌘D duplicates the selected file and keeps its extension")
    try key(45, to: pid, flags: [.maskCommand, .maskShift])
    let field = try get("rename.name")
    try require(AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, "Sorted" as CFString) == .success,
                "Could not set new folder name")
    try press(get("rename.confirm"), "create test folder")
    _ = try get("item.Sorted")
    try require(try fm.contentsOfDirectory(atPath: target.path).isEmpty, "New folder should be empty")
    print("PASS: ⇧⌘N creates an empty folder with the chosen name")

    try clickObserved(get("item.A.txt"), flags: .maskControl)
    try require(until(4) { labeled("ZIP으로 압축", in: app) != nil }, "No ZIP command")
    try press(labeled("ZIP으로 압축", in: app), "compress the original")
    let archive = folder.appendingPathComponent("A.txt.zip")
    try require(until(5) { fm.fileExists(atPath: archive.path) }, "Missing ZIP")
    let unzip = Process()
    let output = Pipe()
    unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
    unzip.arguments = ["-p", archive.path, "A.txt"]
    unzip.standardOutput = output
    try unzip.run()
    let unpacked = output.fileHandleForReading.readDataToEndOfFile()
    unzip.waitUntilExit()
    try require(unzip.terminationStatus == 0 && unpacked == bytes, "ZIP content mismatch")
    print("PASS: the ZIP command produces an archive readable by macOS unzip with matching contents")

    for (source, action) in [(original, "copy"), (duplicate, "move")] {
        let row = try get("item." + source.lastPathComponent)
        try clickObserved(row)
        let frame = try observedFrame(get("item.Sorted"))
        try require(process.isActive, "Test app is not active before internal drag")
        try dragFile(row, to: CGPoint(x: frame.midX, y: frame.midY), sourcePID: pid)
        let confirm = try get("transfer." + action)
        let destination = target.appendingPathComponent(source.lastPathComponent)
        try require(!fm.fileExists(atPath: destination.path), "Drag changed a file before confirmation")
        try press(confirm, "confirm internal " + action)
        try require(until(6) { (try? Data(contentsOf: destination)) == bytes }, "Missing result of " + action)
        try require(fm.fileExists(atPath: source.path) == (action == "copy"), "Unexpected source state after " + action)
        print("PASS: internal drag and explicit \(action) preserved contents and correct source state")
    }
    try require(try Data(contentsOf: original) == bytes, "Original was changed during file management")
}

func runImportChecks(sourceURL: URL, senderURL: URL) throws {
    try requireFeatureTestApp(sourceURL)
    try requireSandboxed(senderURL, readOnly: true)
    try require(Bundle(url: senderURL)?.bundleIdentifier == "com.onebutton.desktop.drag-fixture", "Unexpected drag sender")
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent("Import-\(UUID())", isDirectory: true)
    let inbox = folder.appendingPathComponent("Inbox", isDirectory: true)
    try fm.createDirectory(at: inbox, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: folder) }
    let probe = inbox.appendingPathComponent("preflight.txt")
    let marker = Data("Existing file".utf8)
    try marker.write(to: probe)
    let sender = try launchDragApp(senderURL, arguments: ["--send", probe.path])
    defer { stopDragApp(sender) }
    let fixture = AXUIElementCreateApplication(sender.processIdentifier)
    try require(until(5) { receiveState(fixture)?["preflightDenied"] as? Bool == true }, "Sender can access Inbox")
    let app = try launchDragApp(sourceURL, arguments: ["--ui-testing", "--reset-test-state"])
    defer { stopDragApp(app) }
    let ax = AXUIElementCreateApplication(app.processIdentifier)
    try connectTestFolder(folder, source: app, sourceURL: sourceURL, sourceAX: ax)
    try showTestPanel(app, at: sourceURL, in: ax)
    try press(identified("desktop.pin", in: ax), "pin for external drag")
    try require(until(4) { labeled("고정 해제", in: ax) != nil }, "Could not pin for drag")
    sender.activate(options: [])
    try require(until(4) { sender.isActive }, "Could not activate drag sender")
    guard let item = identified("fixture.dropzone", in: fixture),
          let row = identified("desktop.item.Inbox", in: ax) else { throw SmokeFailure(description: "Missing drag endpoints") }
    let from = try observedFrame(item)
    let to = try observedFrame(row)
    let end = CGPoint(x: to.midX, y: to.midY)
    try require(hit(CGPoint(x: from.midX, y: from.midY), pid: sender.processIdentifier) && hit(end, pid: app.processIdentifier),
                "Import source or destination is obscured")
    try dragFile(item, to: end, sourcePID: sender.processIdentifier)
    let copy = inbox.appendingPathComponent("incoming.txt")
    try require(until(8) { (try? Data(contentsOf: copy)) == Data("Incoming sample".utf8) }, "Import did not reach Inbox")
    try require(until(4) { receiveState(fixture)?["copySent"] as? Bool == true }, "Source changed or drag was not copy-only")
    try require(try Data(contentsOf: probe) == marker && !fm.fileExists(atPath: folder.appendingPathComponent("incoming.txt").path),
                "Unexpected modification in either folder")
    print("PASS: external file URL copied to Inbox, preserving sender bytes and unrelated files")
    pumpRunLoop(0.65)
    try require(hit(end, pid: app.processIdentifier), "Inbox obscured after reload")
    try dragFile(item, to: end, sourcePID: sender.processIdentifier, hover: 2)
    try require(until(3) { receiveState(fixture)?["copySent"] as? Bool == true }, "Promise drag rejected")
    try verifyFolderName("Inbox", in: ax)
    let promised = inbox.appendingPathComponent("promised.txt")
    try require(until(8) { (try? Data(contentsOf: promised)) == Data("Promised sample".utf8) },
                "Promised file did not reach the spring-loaded Inbox")
    print("PASS: hovering enters Inbox and a promised file is delivered there")
    let title = "Folder In Bar — UI Test \(app.processIdentifier)"
    var allowed: Set<pid_t> = [app.processIdentifier]
    if let relay = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first {
        allowed.insert(relay.processIdentifier)
    }
    func testButton() -> AXUIElement? {
        menuBarControl(ownerPIDs: allowed) { button in
            [kAXDescriptionAttribute, kAXTitleAttribute, kAXHelpAttribute, kAXIdentifierAttribute].contains { value(button, $0) as? String == title }
        }
    }
    if testButton() == nil, let control = overflowControl(),
       value(control, kAXDescriptionAttribute) as? String == "가려진 메뉴 막대 항목 보기" {
        try clickObserved(control)
        pumpRunLoop(0.6)
    }
    guard let button = testButton(), let frame = try? observedFrame(button), !frame.isEmpty else {
        print("SKIP: Menu bar button is not directly exposed by the isolated test process")
        return
    }
    try dragFile(item, to: CGPoint(x: frame.midX, y: frame.midY), sourcePID: sender.processIdentifier)
    let numbered = inbox.appendingPathComponent("incoming 2.txt")
    try require(until(8) { (try? Data(contentsOf: numbered)) == Data("Incoming sample".utf8) },
                "Status button did not accept the file")
    print("PASS: direct menu bar drop preserved the earlier copy")
}

func runFeatureChecks(root: URL, sourceURL: URL, receiverURL: URL) throws {
    try requireFeatureTestApp(sourceURL)
    try requireSandboxed(receiverURL, readOnly: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Folder-Test-\(UUID())", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let report = folder.appendingPathComponent("notes.PDF")
    let photo = folder.appendingPathComponent("image.png")
    let page = NSTextField(labelWithString: "Test document")
    page.sizeToFit()
    let data = page.dataWithPDF(inside: page.bounds)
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
    try press(get("pin"), "pin before switching apps")
    try require(until(3) { labeled("고정 해제", in: app) != nil }, "Pin not enabled")
    receiver.activate(options: [])
    try require(until(4) { receiver.isActive }, "Receiver did not activate")
    pumpRunLoop(0.5)
    try require(ownedOnscreenWindow(process.processIdentifier) != nil && identified("desktop." + file, in: app) != nil,
                "Pinned popover disappeared on app switch")
    process.activate(options: [])
    try require(until(4) { process.isActive }, "Source did not reactivate")
    try press(get("pin"), "unpin after switching apps")
    try require(until(3) { labeled("창 고정", in: app) != nil }, "Pin not disabled")
    print("PASS: pinned popup survives an app switch and can be unpinned")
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
    let subfolder = folder.appendingPathComponent("More", isDirectory: true)
    let text = Data("Cross-folder test".utf8)
    try FileManager.default.createDirectory(at: subfolder, withIntermediateDirectories: false)
    try text.write(to: subfolder.appendingPathComponent("other.txt"))
    _ = try get("item.More")
    try click(file)
    try key(11, to: pid, flags: .maskCommand)
    try checkShare(true, label: "첨부 항목 1개 공유…")
    try doubleClickObserved(get("item.More"))
    try click("item.other.txt")
    try key(11, to: pid, flags: .maskCommand)
    try checkShare(true, label: "첨부 항목 2개 모두 공유…")
    try click("photos")
    try press(get("photos.all"), "add a photo to files from two folders")
    try checkShare(true, label: "첨부 항목 3개 모두 공유…")
    let batch = try get("attachments.drag")
    let bounds = try observedFrame(batch)
    try require(hit(point, pid: receiver.processIdentifier) && hit(CGPoint(x: bounds.midX, y: bounds.midY), pid: pid),
                "Staged drag is obscured")
    try dragFile(batch, to: point, sourcePID: pid)
    try require(until(6) { (receiveState(target)?["drops"] as? [[String: Any]])?.count == 5 }, "Missing staged drop")
    guard let result = receiveState(target), let received = result["drops"] as? [[String: Any]],
          let actions = result["sourceMasks"] as? [UInt], received.count == 5 else {
        throw SmokeFailure(description: "Unreadable staged drop")
    }
    try require(actions == [NSDragOperation.copy.rawValue, NSDragOperation.copy.rawValue] &&
                received[2]["sha256"] as? String == hash(data) && received[3]["sha256"] as? String == hash(text) &&
                (received[4]["name"] as? String)?.hasSuffix(".png") == true && (received[4]["byteCount"] as? Int ?? 0) > 0,
                "Wrong staged contents or operation")
    try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        .write(to: root.appendingPathComponent("staged.json"))
    print("PASS: PDF, text from another folder and generated photo received together in order, copy only")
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
    try require(args.count == 4 || (args.count == 5 && !args[3].hasPrefix("--") && ["--check-photo-window", "--check-import"].contains(args[4])),
                "usage: feature_smoke.sh RESULT_DIRECTORY TEST_APP ( --check-folders | --check-commands | --check-search | --check-management | RECEIVER [--check-photo-window|--check-import] )")
    let root = URL(fileURLWithPath: args[1])
    let sourceURL = URL(fileURLWithPath: args[2])
    if args[3] == "--check-commands" {
        try runCommandChecks(root: root, sourceURL: sourceURL)
    } else if args[3] == "--check-management" {
        try runManagementChecks(root: root, sourceURL: sourceURL)
    } else if args[3] == "--check-search" {
        try runSearchChecks(root: root, sourceURL: sourceURL)
    } else if args[3] == "--check-folders" {
        try runFolderChecks(root: root, sourceURL: sourceURL)
    } else if args.count == 5 && args[4] == "--check-import" {
        try runImportChecks(sourceURL: sourceURL, senderURL: URL(fileURLWithPath: args[3]))
    } else {
        try runFeatureChecks(root: root, sourceURL: sourceURL, receiverURL: URL(fileURLWithPath: args[3]))
    }
} catch {
    fputs("FAIL: \(error)\n", stderr)
    exit(1)
}
