// Compiled after existing UI and drag helpers by localization_smoke.sh.
func runLocalizationChecks(root: URL, sourceURL: URL) throws {
    try require(AXIsProcessTrusted(), "Accessibility permission is unavailable")
    try require(NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.loginwindow",
                "The Mac is locked; no UI input was sent")
    try requireStoreTestApp(sourceURL)
    let artifacts = root.appendingPathComponent(".test-artifacts")
    try FileManager.default.createDirectory(at: artifacts, withIntermediateDirectories: true)
    var results: [[String: Any]] = []
    for language in ["en", "ko"] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("FolderInBar-Language-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let document = folder.appendingPathComponent("문서 10 & notes.txt")
        let second = folder.appendingPathComponent("Sample 2.txt")
        let original = Data("Folder In Bar localization fixture.\n".utf8)
        let process = try launchDragApp(sourceURL, arguments: ["--ui-testing", "--reset-test-state",
            "-AppleInterfaceStyle", language == "en" ? "Light" : "Dark",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_US" : "ko_KR"])
        defer {
            if openTestDocumentExists(document) { try? closeDragFixtureDocument(document) }
            stopDragApp(process)
            try? FileManager.default.removeItem(at: folder)
        }
        process.activate(options: [])
        pumpRunLoop(1)
        let app = AXUIElementCreateApplication(process.processIdentifier)
        func text(_ english: String, _ korean: String) -> String { language == "en" ? english : korean }
        func expect(_ english: String, _ korean: String) throws {
            let label = text(english, korean)
            try require(until(4) { labeled(label, in: app) != nil }, "\(language): missing translated label: \(label)")
        }
        try showTestPanel(process, at: sourceURL, in: app)
        try expect("Connect Folder", "폴더 연결")
        try expect("Your Folder at Hand", "폴더를 가까이")
        try expect("Connect Folder…", "폴더 연결…")
        try expect("List View", "목록 보기")
        try expect("Grid View", "아이콘 보기")
        try expect("Refresh", "새로고침")
        try expect("Settings", "설정")
        try expect("Add from Photos", "사진에서 추가")
        screenshot(process.processIdentifier, to: artifacts.appendingPathComponent("localization-\(language)-onboarding.png"))
        print("PASS \(language): onboarding and toolbar labels")

        try showTestPanel(process, at: sourceURL, in: app)
        try press(identified("desktop.sort", in: app), "localized sort menu")
        for pair in [("Name", "이름"), ("Kind", "종류"), ("Size", "크기"), ("Tags", "태그"),
                     ("Application", "응용 프로그램"), ("Ascending", "오름차순"), ("Descending", "내림차순")] {
            try expect(pair.0, pair.1)
        }
        guard let dates = identified("desktop.sort.dates", in: app) ?? labeled(text("Date", "날짜"), in: app) else {
            throw SmokeFailure(description: "Localized Date submenu missing")
        }
        try hoverObserved(dates)
        for pair in [("Date Last Opened", "최근 사용일"), ("Date Added", "추가된 날짜"),
                     ("Date Modified", "수정일"), ("Date Created", "생성일")] { try expect(pair.0, pair.1) }
        try press(identified("desktop.sort.modified", in: app) ?? labeled(text("Date Modified", "수정일"), in: app),
                  "select localized date sorting")
        try require(until(3) { labeled(text("Date Modified", "수정일"), in: app) == nil }, "Date menu did not close")
        pumpRunLoop(0.3)
        try showTestPanel(process, at: sourceURL, in: app)
        try press(identified("desktop.settings", in: app), "localized settings")
        try expect("Quit", "종료")
        try expect("Show Icon in Dock", "Dock에 아이콘 표시")
        try expect("Keyboard Shortcut…", "키보드 단축키…")
        try expect("Launch at Login", "로그인 시 자동 실행")
        try expect("Privacy Policy", "개인정보 처리방침")
        try expect("Help & Support", "도움말 및 문의")
        guard let size = identified("desktop.icon-size", in: app) ?? labeled(text("Icon Size", "아이콘 크기"), in: app) else {
            throw SmokeFailure(description: "Localized Icon Size submenu missing")
        }
        try hoverObserved(size)
        for pair in [("Small", "작게"), ("Medium", "보통"), ("Large", "크게")] { try expect(pair.0, pair.1) }
        try press(identified("desktop.icon-size.large", in: app) ?? labeled(text("Large", "크게"), in: app), "large icons")
        try require(until(3) { labeled(text("Large", "크게"), in: app) == nil }, "Icon size menu did not close")
        pumpRunLoop(0.3)
        try showTestPanel(process, at: sourceURL, in: app)
        print("PASS \(language): sort/date, settings and icon size menus")

        try press(identified("desktop.connect", in: app), "open initial folder picker")
        try expect("Cancel", "취소")
        try press(labeled(text("Cancel", "취소"), in: app), "cancel folder connection")
        try require(until(5) { identified("desktop.connect", in: app) != nil },
                    "Cancelling the folder picker did not restore the popover")
        try press(identified("desktop.connect", in: app), "connect isolated empty folder")
        try expect("Connect", "연결")
        try expect("Choose a folder to open or share its items, or move them to the Trash after confirmation.",
                   "폴더를 선택하면 항목을 열거나 다른 앱에 전달할 수 있습니다. 선택한 항목을 휴지통으로 옮길 때는 먼저 확인을 받습니다.")
        try require(NSWorkspace.shared.frontmostApplication?.processIdentifier == process.processIdentifier,
                    "Folder picker is not frontmost; no path typed")
        try key(5, to: process.processIdentifier, flags: [.maskCommand, .maskShift], system: true)
        pumpRunLoop(0.5)
        var field: AXUIElement?
        try require(until(4) {
            field = elementValue(app, kAXFocusedUIElementAttribute)
            return field.map { [kAXTextFieldRole, kAXComboBoxRole].contains(value($0, kAXRoleAttribute) as? String ?? "") } == true
        }, "Picker path field missing")
        guard let field else { throw SmokeFailure(description: "Picker path field disappeared") }
        try require(AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, folder.path as CFString) == .success,
                    "Could not set test directory in folder picker")
        try require(until(3) { value(field, kAXValueAttribute) as? String == folder.path }, "Unexpected picker path")
        pumpRunLoop(0.6)
        try require(NSWorkspace.shared.frontmostApplication?.processIdentifier == process.processIdentifier,
                    "Picker lost focus before confirmation")
        try key(36, to: process.processIdentifier, system: true)
        try require(until(4) { labeled(folder.lastPathComponent, in: app) != nil }, "Picker did not navigate to fixture")
        try press(labeled(text("Connect", "연결"), in: app), "confirm isolated folder")
        try require(until(5) { labeled(text("Connect", "연결"), in: app) == nil }, "Picker did not close")
        try expect("0 items", "0개 항목")
        try verifyFolderName(folder.lastPathComponent, in: app)
        try require(until(4) { identified("desktop.path.more", in: app) != nil }, "Missing path menu")
        if let path = identified("desktop.path.more", in: app) {
            let labels = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXHelpAttribute]
                .compactMap { value(path, $0) as? String }
            try require(labels.contains(text("Folder Path", "폴더 경로")), "Unexpected path menu labels: \(labels)")
        }
        try require(identified("desktop.path.0", in: app) != nil, "Missing connected folder in path bar")
        try expect("Change Folder…", "폴더 변경…")
        try expect("Show Sidebar", "사이드바 보기")
        try press(identified("desktop.sidebar", in: app), "show localized sidebar")
        try expect("Hide Sidebar", "사이드바 가리기")
        try expect("Main Folder", "기본 폴더")
        try expect("Favorites", "즐겨찾기")
        try expect("Add to Favorites", "즐겨찾기에 추가")
        try expect("Enclosing Folder", "상위 폴더")
        try press(identified("desktop.sidebar", in: app), "hide localized sidebar")
        print("PASS \(language): sidebar, favorite and folder navigation labels")
        try expect("Search", "검색")
        try press(identified("desktop.search", in: app), "localized search")
        for pair in [("All", "전체"), ("Images", "이미지"), ("Folders", "폴더"), ("Today", "오늘"), ("Done", "완료")] {
            try expect(pair.0, pair.1)
        }
        try press(identified("desktop.search.done", in: app), "dismiss search")
        try require(until(3) { identified("desktop.search.field", in: app) == nil }, "Search did not close")
        print("PASS \(language): Photos button and search filters")
        for (file, count) in [(document, 1), (second, 2)] {
            try original.write(to: file)
            try press(identified("desktop.refresh", in: app), "refresh localized file count")
            try expect(count == 1 ? "1 item" : "2 items", "\(count)개 항목")
            try expect(file.lastPathComponent, file.lastPathComponent)
        }
        guard let hoverTarget = identified("desktop.item.\(second.lastPathComponent)", in: app) else {
            throw SmokeFailure(description: "Missing hover target")
        }
        try hoverObserved(hoverTarget)
        screenshot(process.processIdentifier, to: artifacts.appendingPathComponent("localization-\(language)-files.png"))
        print("PASS \(language): folder picker, raw filenames, zero/one/multiple counts")

        for layout in ["list", "grid"] {
            if identified("desktop.sort", in: app) == nil {
                try showTestPanel(process, at: sourceURL, in: app)
            }
            try press(identified("desktop.view.\(layout)", in: app), "localized \(layout) view")
            try require(until(3) { identified("desktop.item.\(document.lastPathComponent)", in: app) != nil }, "Fixture missing")
            try clickObserved(identified("desktop.item.\(document.lastPathComponent)", in: app)!)
            pumpRunLoop(NSEvent.doubleClickInterval + 0.2)
            try require(!openTestDocumentExists(document), "Single click unexpectedly opened fixture")
            var item = identified("desktop.item.\(document.lastPathComponent)", in: app)!
            var selected = false
            for _ in 0..<4 {
                if value(item, kAXSelectedAttribute) as? Bool == true { selected = true; break }
                guard let parent = elementValue(item, kAXParentAttribute) else { break }
                item = parent
            }
            try require(selected, "Single click did not select fixture")
            try expect("Share…", "공유…")
            try doubleClickObserved(identified("desktop.item.\(document.lastPathComponent)", in: app)!)
            try closeDragFixtureDocument(document)
            try require(until(3) { identified("desktop.sort", in: app) == nil }, "Double-click did not close popup")
            print("PASS \(language): \(layout) selection, open and dismiss")
        }
        for file in [document, second] { try require(try Data(contentsOf: file) == original, "Fixture content changed") }
        results.append(["language": language, "menus": true, "picker": true, "pluralCounts": true,
                        "rawNamesPreserved": true, "singleAndDoubleClicks": true, "originalsPreserved": true])
        print("PASS \(language): list/grid single selection, double opening, original preservation")
    }
    try JSONSerialization.data(withJSONObject: ["checks": results, "systemLanguageChanged": false],
                               options: [.prettyPrinted, .sortedKeys])
        .write(to: artifacts.appendingPathComponent("localization-smoke-result.json"))
}

setbuf(stdout, nil)
do {
    try require(CommandLine.arguments.count == 3, "usage: script/localization_smoke.sh PROJECT_ROOT STORE_DEBUG_APP")
    try runLocalizationChecks(root: URL(fileURLWithPath: CommandLine.arguments[1]),
                              sourceURL: URL(fileURLWithPath: CommandLine.arguments[2]))
    print("Native English/Korean localization checks completed.")
} catch {
    fputs("FAIL: \(error)\n", stderr)
    exit(1)
}
