// Run via feature_smoke.sh. Only a generated photo, an isolated sandbox, and temporary files are used.
func runFeatureChecks(root: URL, sourceURL: URL, receiverURL: URL) throws {
    try require(AXIsProcessTrusted(), "Accessibility permission unavailable")
    try require(NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.loginwindow", "Mac locked")
    try requireStoreTestApp(sourceURL)
    try require(Bundle(url: sourceURL)?.bundleIdentifier == "com.onebutton.desktop.dragtest", "Use an isolated .dragtest bundle")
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
    try require([4, 5].contains(CommandLine.arguments.count), "usage: feature_smoke.sh RESULT_DIRECTORY TEST_APP RECEIVER [--check-photo-window]")
    let args = CommandLine.arguments.map { URL(fileURLWithPath: $0) }
    try runFeatureChecks(root: args[1], sourceURL: args[2], receiverURL: args[3])
} catch {
    fputs("FAIL: \(error)\n", stderr)
    exit(1)
}
