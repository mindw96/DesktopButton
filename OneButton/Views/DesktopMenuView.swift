import AppKit
import SwiftUI

struct DesktopMenuView: View {
    @ObservedObject var store: DesktopStore
    @ObservedObject var session: MenuSession
    @ObservedObject private var photos: PhotoAttachments
    @FocusState private var searching: Bool
    #if !APP_STORE
    @ObservedObject var updateController: UpdateController
    #endif
    @ObservedObject var loginItemController: LoginItemController
    @ObservedObject var dockIconController: DockIconController
    @ObservedObject var popoverSize: PopoverSize
    let dismiss: () -> Void
    @State private var selection = DesktopSelection()
    // Keyboard focus alone must never add a file to a share or trash operation.
    @State private var initialLead: FileSelectionKey?
    @State private var awaitingFirstItem = false
    @State private var marqueeRect: CGRect?
    @State private var pendingTrash: [DesktopItem] = []
    @State private var renaming: DesktopItem?
    @State private var editedName = ""
    @State private var revealKey: FileSelectionKey?
    @State private var creatingFolder = false
    @ObservedObject private var shelf: AttachmentShelf
    @State private var focusedAttachment: FileSelectionKey?
    @State private var displayedFilter = FolderFilter()
    @FocusState private var filesAreFocused: Bool
    @AccessibilityFocusState(for: .voiceOver) private var spokenFile: FileSelectionKey?
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    private var layout: DesktopLayout { store.layout }
    private var iconSize: DesktopIconSize { store.iconSize }
    @AppStorage private var showsSidebar: Bool

    #if APP_STORE
    init(store: DesktopStore, session: MenuSession, loginItemController: LoginItemController,
         dockIconController: DockIconController,
         popoverSize: PopoverSize,
         defaults: UserDefaults = .standard, dismiss: @escaping () -> Void) {
        self.store = store
        self.session = session
        self.photos = session.photos
        self.loginItemController = loginItemController
        self.dockIconController = dockIconController
        self.popoverSize = popoverSize
        self.dismiss = dismiss
        _showsSidebar = AppStorage(wrappedValue: false, "folderSidebarVisible", store: defaults)
        self.shelf = session.shelf
    }
    #else
    init(store: DesktopStore, session: MenuSession, updateController: UpdateController, loginItemController: LoginItemController,
         dockIconController: DockIconController,
         popoverSize: PopoverSize,
         defaults: UserDefaults = .standard, dismiss: @escaping () -> Void) {
        self.store = store
        self.session = session
        self.photos = session.photos
        self.updateController = updateController
        self.loginItemController = loginItemController
        self.dockIconController = dockIconController
        self.popoverSize = popoverSize
        self.dismiss = dismiss
        _showsSidebar = AppStorage(wrappedValue: false, "folderSidebarVisible", store: defaults)
        self.shelf = session.shelf
    }
    #endif

    var body: some View {
        VStack(spacing: 0) {
            if let transfer = session.transfer {
                transferForm(transfer)
            } else if creatingFolder {
                renameForm(nil)
            } else if let renaming {
                renameForm(renaming)
            } else if pendingTrash.isEmpty {
                header
                Divider()
                if session.searchVisible && store.hasConnection {
                    FolderSearchBar(session: session, focus: $searching, finish: focusResults,
                                    close: closeSearch, escape: escape)
                    Divider()
                }
                if let message = store.errorMessage {
                    errorBanner(message)
                    Divider()
                }
                HStack(spacing: 0) {
                    if sidebarWidth > 0 {
                        FolderSidebar(store: store, navigate: navigate, add: addFavorite, remove: removeFavorite)
                            .frame(width: sidebarWidth)
                        Divider()
                    }
                    content.id(store.folderURL)
                        .background { DropSite(location: store.location, isPane: true) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                if !compactPath, store.folderURL != nil {
                    pathBar
                    Divider()
                }
                if hasAttachments {
                    AttachmentTray(photos: photos, files: attachmentFiles, invalid: shelf.invalid,
                                   revision: store.currentFolderRevision, canExport: canExport,
                                   focus: $focusedAttachment, preview: previewAttachments,
                                   removeFile: removeAttachment,
                                   clear: clearAttachments, dragURLs: exportSelection)
                    Divider()
                }
                footer
            } else {
                trashConfirmation
            }
        }
        .frame(width: popoverSize.size.width, height: popoverSize.size.height)
        .background {
            if renaming == nil && !creatingFolder && session.transfer == nil && pendingTrash.isEmpty && !searching && canInteract && marqueeRect == nil {
                fileShortcuts.hidden().accessibilityHidden(true)
                if filesAreFocused && focusedAttachment == nil {
                    FileTypeAhead(items: store.items) { select($0, modifiers: []) }.frame(width: 0, height: 0)
                }
            }
        }
        .onExitCommand(perform: escape)
        .onChange(of: focusedAttachment) { key in
            guard key != nil else { return }
            searching = false
            initialLead = nil
            if !shelf.files.isEmpty { selection = DesktopSelection() }
        }
        .onChange(of: session.navigationRevision) { _ in
            creatingFolder = false
            if session.transfer?.destination != store.location { session.transfer = nil }
            renaming = nil
            initialLead = nil
            pendingTrash = []
            spokenFile = nil
            marqueeRect = nil
            selection = DesktopSelection()
            searching = false
        }
        .alert("Unable to Change Settings", isPresented: Binding(
            get: { loginItemController.errorMessage != nil || dockIconController.errorMessage != nil },
            set: { if !$0 { loginItemController.dismissError(); dockIconController.dismissError() } }
        )) {
            Button("OK", role: .cancel) {
                loginItemController.dismissError()
                dockIconController.dismissError()
            }
        } message: {
            Text(dockIconController.errorMessage ?? loginItemController.errorMessage ?? "")
        }
        .onMoveCommand { direction in moveSelection(direction) }
        .onChange(of: store.folderURL) { _ in
            selection = DesktopSelection()
            awaitingFirstItem = store.isProjecting && store.items.isEmpty
            initialLead = session.filter.isActive ? nil : selection.returnFallback(in: store.items, hasPhotos: hasAttachments)
            if session.filter.isActive { session.searchVisible = true }
        }
        .onChange(of: store.items) { items in
            selection.reconcile(with: items)
            if initialLead != items.first?.selectionKey { initialLead = nil }
            if awaitingFirstItem && !store.isProjecting {
                awaitingFirstItem = false
                if !session.filter.isActive {
                    initialLead = selection.returnFallback(in: items, hasPhotos: hasAttachments)
                }
            }
        }
        .onChange(of: selection.ids) { ids in
            if !ids.isEmpty { initialLead = nil; focusedAttachment = nil }
        }
        .onChange(of: session.filter) { _ in initialLead = nil }
        // Apply the reveal after navigation and folder changes have cleared the previous selection.
        .onChange(of: revealKey) { key in
            guard let key else { return }
            selectResults([key])
            revealKey = nil
        }
        .onChange(of: hasAttachments) { active in
            if active { initialLead = nil } else { focusedAttachment = nil }
        }
        .onDisappear { pendingTrash = []; renaming = nil; creatingFolder = false }
    }

    private var fileShortcuts: some View {
        ZStack {
            if store.hasConnection {
                Button("New Folder…") { startNewFolder() }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(store.folderURL == nil || store.isLoading)
                Button("Main Folder") { navigate(.root(nil)) }
                    .keyboardShortcut("1", modifiers: .command)
                ForEach(Array(store.favorites.prefix(8).enumerated()), id: \.element.id) { index, folder in
                    Button(folder.name) { navigate(.root(folder.id)) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 2))), modifiers: .command)
                }
                Button("Paste") { Task { await store.pasteFiles() } }
                    .keyboardShortcut("v", modifiers: .command)
                    .disabled(store.folderURL == nil || store.isLoading)
                Button("Show Hidden Files") { Task { await store.toggleHiddenFiles() } }
                    .keyboardShortcut(".", modifiers: [.command, .shift])
                    .disabled(store.isLoading)
            }
            if !store.items.isEmpty {
                Button("Open Selected File") { openSelection() }
                    .keyboardShortcut(.defaultAction)
                Button("Select All") { selection.selectAll(in: store.items) }
                    .keyboardShortcut("a", modifiers: .command)
            }
            if focusedAttachment != nil || (hasAttachments && selection.ids.isEmpty) {
                Button("Quick Look") { previewAttachments() }
                    .keyboardShortcut(.space, modifiers: [])
            } else if !selection.ids.isEmpty {
                Button("Quick Look") { perform(.preview) }
                    .keyboardShortcut(.space, modifiers: [])
            }
            if !selection.ids.isEmpty {
                Button("Duplicate") { perform(.duplicate) }
                    .keyboardShortcut("d", modifiers: .command)
                    .disabled(!canChangeSelection)
                Button("Add to Attachments") { perform(.addToShelf) }
                    .keyboardShortcut("b", modifiers: .command)
                Button("Copy") { perform(.copy) }
                    .keyboardShortcut("c", modifiers: .command)
                Button("Copy Path") { perform(.copyPath) }
                    .keyboardShortcut("c", modifiers: [.command, .option])
            }
        }
    }

    private var header: some View {
        // Keep the file viewport usable when search and attachments share a short panel.
        let showNavigation = store.hasConnection && (showsSidebar || store.canGoBack || store.canGoForward
            || !store.location.path.isEmpty || store.location.favoriteID != nil)
        let compact = popoverSize.size.width >= 480 || (popoverSize.size.height < 360 && !showNavigation)
        let rows = compact ? AnyLayout(HStackLayout(spacing: 5)) : AnyLayout(VStackLayout(spacing: 6))
        return rows {
            HStack(spacing: 5) {
                if store.hasConnection {
                    Button { showsSidebar.toggle() } label: {
                        Image(systemName: "sidebar.left")
                            .foregroundStyle(showsSidebar ? Color.accentColor : .primary)
                            .frame(width: 22, height: 24)
                    }
                    .buttonStyle(.borderless)
                    .keyboardShortcut("s", modifiers: [.control, .command])
                    .help(showsSidebar ? Text("Hide Sidebar") : Text("Show Sidebar"))
                    .accessibilityLabel(showsSidebar ? Text("Hide Sidebar") : Text("Show Sidebar"))
                    .accessibilityIdentifier("desktop.sidebar")
                } else if !compact || popoverSize.size.width >= 360 {
                    Image(systemName: "folder")
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.folderURL?.lastPathComponent ?? String(localized: "Connect Folder"))
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(store.folderURL?.path ?? String(localized: "Choose a folder to connect."))
                        .accessibilityIdentifier("desktop.folder.name")
                    HStack(spacing: 4) {
                        Text(folderSubtitle)
                        if !selection.ids.isEmpty && marqueeRect == nil {
                            FileSizeLabel(items: selectedItems, revision: store.currentFolderRevision)
                        }
                    }
                    .lineLimit(1)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if store.hasConnection {
                    Button {
                        session.searchVisible = true
                        DispatchQueue.main.async {
                            if session.searchVisible { searching = true }
                        }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(session.searchVisible ? Color.accentColor : .primary)
                            .frame(width: 22, height: 24)
                    }
                    .buttonStyle(.borderless)
                    .keyboardShortcut("f", modifiers: .command)
                    .accessibilityIdentifier("desktop.search")
                    .accessibilityLabel("Search")
                    .help("Search (⌘F)")
                }
                Button { session.isPinned.toggle() } label: {
                    Image(systemName: session.isPinned ? "pin.fill" : "pin")
                        .foregroundStyle(session.isPinned ? Color.accentColor : .primary)
                        .frame(width: 22, height: 24)
                }
                .buttonStyle(.borderless)
                .help(session.isPinned ? Text("Unpin Window. Drag the top edge to detach.") : Text("Pin Window"))
                .accessibilityLabel(session.isPinned ? Text("Unpin Window") : Text("Pin Window"))
                .accessibilityIdentifier("desktop.pin")
                settingsMenu
            }
            HStack(spacing: 5) {
                if showNavigation {
                    navigationButtons
                    if !compact { Spacer(minLength: 0) }
                }
                Picker("View", selection: $store.layout) {
                    Image(systemName: "list.bullet")
                        .accessibilityLabel("List View")
                        .accessibilityIdentifier("desktop.view.list")
                        .tag(DesktopLayout.list)
                    Image(systemName: "square.grid.2x2")
                        .accessibilityLabel("Grid View")
                        .accessibilityIdentifier("desktop.view.grid")
                        .tag(DesktopLayout.grid)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .fixedSize()
                if !compact { Spacer(minLength: 0) }
                if #available(macOS 26, *), !compact, !reduceTransparency, contrast == .standard {
                    fileActions.padding(.horizontal, 7).padding(.vertical, 2).glassEffect(.regular, in: .capsule)
                } else {
                    fileActions
                }
            }
        }
        .padding(.horizontal, compact ? 8 : 12)
        .padding(.vertical, popoverSize.size.height < 360 && showNavigation ? 3 : (compact ? 6 : 9))
    }

    private var navigationButtons: some View {
        HStack(spacing: 2) {
            Button { navigate(.back) } label: { Image(systemName: "chevron.left").frame(width: 22, height: 24) }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!store.canGoBack)
                .accessibilityLabel("Back")
                .accessibilityIdentifier("desktop.back")
                .help("Back (⌘[)")
            Button { navigate(.forward) } label: { Image(systemName: "chevron.right").frame(width: 22, height: 24) }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(!store.canGoForward)
                .accessibilityLabel("Forward")
                .accessibilityIdentifier("desktop.forward")
                .help("Forward (⌘])")
            let parent = store.folderURL.flatMap(FolderPathBar.parent(of:))
            Button {
                if !store.location.path.isEmpty { navigate(.ancestor(store.location.path.count - 1)) }
                else if let parent { navigate(.enclosing(parent)) }
            } label: {
                Image(systemName: "arrow.up").frame(width: 22, height: 24)
            }
            .keyboardShortcut(.upArrow, modifiers: .command)
            .disabled(store.location.path.isEmpty && parent == nil)
            .accessibilityLabel("Enclosing Folder")
            .accessibilityIdentifier("desktop.up")
            .help("Enclosing Folder (⌘↑)")
        }
        .disabled(!store.canNavigate || marqueeRect != nil)
        .buttonStyle(.borderless)
    }

    private var fileActions: some View {
        HStack(spacing: 6) {
            if store.hasConnection && photos.entries.isEmpty {
                Button { requestTrash() } label: { Image(systemName: "trash").frame(width: 22, height: 24) }
                    .buttonStyle(.borderless)
                    .help("Move to Trash…")
                    .accessibilityLabel("Move to Trash…")
                    .accessibilityIdentifier("desktop.trash")
                    .keyboardShortcut(.delete, modifiers: .command)
                    .disabled(selection.ids.isEmpty || !canInteract || searching || !canChangeSelection)
            }
            sortMenu.disabled(store.isNavigating)
            Button {
                Task { await store.refresh() }
            } label: {
                ZStack {
                    Image(systemName: "arrow.clockwise").opacity(store.isLoading ? 0 : 1)
                    if store.isLoading { ProgressView().controlSize(.small).accessibilityLabel("Loading Files") }
                }
                .frame(width: 22, height: 24)
            }
            .buttonStyle(.borderless)
            .help("Refresh (⌘R)")
            .accessibilityLabel("Refresh")
            .accessibilityIdentifier("desktop.refresh")
            .keyboardShortcut("r", modifiers: .command)
            .disabled(!store.hasConnection || store.isLoading || store.isChoosingFolder || store.isChangingFiles)
        }
    }

    private var folderSubtitle: String {
        if selection.ids.count > 1 { return String(localized: "\(selection.ids.count) selected") }
        if store.folderURL == nil { return "Folder In Bar" }
        if session.filter.isActive { return String(localized: "\(store.items.count) of \(store.totalItemCount)") }
        return String(localized: "\(store.items.count) items")
    }

    private var sortMenu: some View {
        Menu {
            ForEach([DesktopSort.name, .kind, .size], id: \.self) { sortOption($0) }
            Menu("Date") {
                ForEach(DesktopSort.allCases.filter(\.isDate), id: \.self) { sortOption($0) }
            }
            .accessibilityIdentifier("desktop.sort.dates")
            ForEach([DesktopSort.tags, .application], id: \.self) { sortOption($0) }
            Divider()
            Picker("Sort Direction", selection: $store.sortDirection) {
                ForEach(DesktopSortDirection.allCases, id: \.self) { direction in
                    Text(direction.title)
                        .tag(direction)
                        .accessibilityIdentifier("desktop.sort.\(direction.rawValue)")
                }
            }
            .pickerStyle(.inline)
            Divider()
            Toggle("Keep Folders on Top", isOn: $store.foldersFirst)
                .disabled(!store.canNavigate)
                .accessibilityIdentifier("desktop.sort.folders-first")
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .frame(width: 24, height: 24)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(String(localized: "Sort: \(store.sortCriterion.title) · \(store.sortDirection.title)\nItems with missing information appear last."))
        .accessibilityLabel("Sort")
        .accessibilityValue("\(store.sortCriterion.title), \(store.sortDirection.title)")
        .accessibilityIdentifier("desktop.sort")
    }

    private func sortOption(_ criterion: DesktopSort) -> some View {
        Toggle(criterion.title, isOn: Binding(
            get: { store.sortCriterion == criterion },
            set: { if $0 { Task { await store.setSortCriterion(criterion) } } }
        ))
        .accessibilityIdentifier("desktop.sort.\(criterion.rawValue)")
    }

    @ViewBuilder
    private var content: some View {
        if !store.hasConnection {
            ScrollView {
                VStack(spacing: 14) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("Your Folder at Hand").font(.headline)
                    Text("Connect a folder once to open\nits files right here.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Connect Folder…") { chooseFolder() }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.isChoosingFolder)
                        .accessibilityIdentifier("desktop.connect")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.isFilteringDates || (store.isProjecting && store.items.isEmpty) {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.items.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: store.folderURL != nil ? "tray" : "folder.badge.questionmark")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(emptyMessage).font(.callout).foregroundStyle(.secondary)
                if store.filter.isActive && store.folderURL != nil {
                    Button("Reset Filters") { session.apply(FolderFilter()) }
                        .accessibilityIdentifier("desktop.filter.reset")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { scroll in
                GeometryReader { viewport in
                    ScrollView {
                        Group {
                            if layout == .list {
                                LazyVStack(spacing: fileLayout.spacing) {
                                    ForEach(store.items) { item in itemButton(item) }
                                }
                            } else {
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: fileLayout.spacing),
                                                         count: gridColumnCount), spacing: fileLayout.spacing) {
                                    ForEach(store.items) { item in itemButton(item) }
                                }
                            }
                        }
                        .padding(.horizontal, fileLayout.horizontalInset)
                        .padding(.vertical, fileLayout.verticalInset)
                        .frame(maxWidth: .infinity, minHeight: viewport.size.height, alignment: .topLeading)
                        .background {
                            DesktopMarqueeSurface(layout: fileLayout, items: store.items,
                                                  selection: $selection, rectangle: $marqueeRect,
                                                  focusFiles: { initialLead = nil; filesAreFocused = true })
                                .allowsHitTesting(canInteract)
                                .accessibilityHidden(true)
                        }
                        .overlay(alignment: .topLeading) {
                            if let rect = marqueeRect {
                                Rectangle()
                                    .fill(Color.accentColor.opacity(0.15))
                                    .overlay { Rectangle().strokeBorder(Color.accentColor, lineWidth: 1) }
                                    .frame(width: rect.width, height: rect.height)
                                    .offset(x: rect.minX, y: rect.minY)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .focusable()
                    .focused($filesAreFocused)
                    .onMoveCommand { moveSelection($0) }
                    .onAppear {
                        displayedFilter = store.filter
                        if !searching { filesAreFocused = true }
                        if let lead = selection.visibleLead(in: store.items) { scroll.scrollTo(lead.url) }
                    }
                    .onChange(of: store.isProjecting ? nil : store.filter) { ready in
                        if let ready, ready != displayedFilter {
                            displayedFilter = ready
                            scrollToResult(scroll)
                        }
                    }
                    .onChange(of: searching) { active in
                        if !active && filesAreFocused && session.searchVisible { scrollToResult(scroll) }
                    }
                    .onChange(of: selection.lead?.url) { url in
                        if marqueeRect == nil, let url { scroll.scrollTo(url) }
                    }
                    .onChange(of: layout) { _ in
                        if let url = selection.lead?.url { scroll.scrollTo(url) }
                    }
                    .onChange(of: gridColumnCount) { _ in
                        if let url = selection.lead?.url { scroll.scrollTo(url) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var sidebarWidth: CGFloat {
        showsSidebar && store.hasConnection ? DesktopLayout.sidebarWidth(for: popoverSize.size.width) : 0
    }

    private var gridColumnCount: Int {
        let width = popoverSize.size.width - sidebarWidth - (sidebarWidth > 0 ? 1 : 0)
        return DesktopLayout.columnCount(for: width, iconSize: iconSize)
    }

    private var fileLayout: DesktopMarqueeLayout {
        DesktopMarqueeLayout(layout: layout, iconSize: iconSize, columnCount: gridColumnCount)
    }

    private var canInteract: Bool {
        store.canUseItems && session.filter == store.filter
    }

    private func itemButton(_ item: DesktopItem) -> some View {
        let selected = selection.contains(item)
        let focused = filesAreFocused && !searching && initialLead != nil && initialLead == item.selectionKey
        let shape = RoundedRectangle(cornerRadius: layout == .list ? 5 : 8)
        let outlined = selected && (layout == .grid || contrast == .increased || differentiate)
        let parent = store.relativeParent(of: item)
        let detail = layout == .list ? (parent ?? item.detail(for: store.sortCriterion)) : nil
        let hidden = item.isHidden ? String(localized: "Hidden") : nil
        let cloud = item.isDownloadPending ? String(localized: "Not Downloaded") : nil
        let value = [hidden, cloud, detail ?? parent].compactMap { $0 }.joined(separator: ", ")
        let button = Button {
            select(item, modifiers: [])
        } label: {
            if layout == .list {
                DesktopItemRow(item: item, detail: detail, isOpening: store.openingURLs.contains(item.url),
                               iconSize: iconSize.listSize)
                    .frame(height: fileLayout.rowHeight)
                    .padding(.horizontal, 6)
                    .padding(.trailing, differentiate ? 16 : 0)
            } else {
                DesktopItemTile(item: item, isOpening: store.openingURLs.contains(item.url),
                                iconSize: iconSize.gridSize, revision: store.currentFolderRevision)
            }
        }
        .buttonStyle(.plain)
        let styled = button
            .overlay(alignment: .topLeading) {
                if item.isHidden {
                    Image(systemName: "eye.slash.fill")
                        .font(.caption2).padding(2).background(.regularMaterial, in: Circle())
                        .allowsHitTesting(false)
                }
            }
            .background(selected ? Color.accentColor.opacity(0.18) : .clear, in: shape)
            .overlay {
                if focused {
                    shape.strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                } else if outlined {
                    shape.strokeBorder(contrast == .increased ? Color.primary : Color.accentColor.opacity(0.65))
                }
            }
            .overlay(alignment: .topTrailing) {
                if selected && differentiate {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color(nsColor: .textBackgroundColor), Color.primary)
                        .padding(3)
                        .accessibilityHidden(true)
                }
            }
        return styled.overlay { pointerSurface(for: item) }
            .background {
                if let target = store.childLocation(for: item) { DropSite(location: target) }
            }
            .disabled(!canInteract || item.selectionKey == nil)
            .id(item.id)
            .help(parent.map { $0 + "/" + item.name } ?? String(localized: "\(item.name)\nDrag from empty space to select items. Drag selected items to another app."))
            .accessibilityIdentifier("desktop.item.\(item.name)")
            .accessibilityLabel(item.name)
            .accessibilityValue(value)
            .accessibilityFocused($spokenFile, equals: item.selectionKey)
            .accessibilityHint(item.isDirectory
                               ? String(localized: "Click once to select, or double-click to browse this folder.")
                               : String(localized: "Click once to select, double-click to open, or drag to another app to attach."))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityAction(named: "Open") { open(item) }
            .accessibilityAction(named: selected ? Text("Remove from Selection") : Text("Add to Selection")) {
                select(item, modifiers: .command)
            }
            .accessibilityActions { fileActions(for: item, selected: selected) }
    }

    private func pointerSurface(for item: DesktopItem) -> some View {
        FilePointerSurface(
            clicked: { modifiers, count in
                select(item, modifiers: modifiers)
                if count == 2 && modifiers.intersection([.command, .shift]).isEmpty { open(item) }
            },
            dragURLs: { modifiers in
                if !selection.contains(item) { select(item, modifiers: modifiers) }
                guard selection.contains(item) else { return [] }
                return store.dragURLs(for: selectedItems)
            },
            showContext: {
                if !selection.contains(item) { select(item, modifiers: []) }
            },
            requestTrash: { if selection.contains(item) { requestTrash() } },
            canTrash: photos.entries.isEmpty && !store.openingURLs.contains(item.url) && !store.isNested(item),
            fileMenu: { view in
                guard selection.contains(item), canInteract else { return nil }
                let original = selection.ids
                return FileCommand.menu(for: selectedItems, store: store) { [weak view] command in
                    guard view?.window != nil, selection.ids == original else { return }
                    perform(command)
                }
            },
            shareItem: {
                guard selection.contains(item), canInteract else { return nil }
                return session.sharing.menuItem(for: store.dragURLs(for: selectedItems),
                                                excludingPhotos: hasAttachments)
            },
            reveal: {
                guard selection.contains(item), canInteract else { return }
                let urls = store.dragURLs(for: selectedItems)
                guard !urls.isEmpty else { return }
                dismiss()
                NSWorkspace.shared.activateFileViewerSelecting(urls)
            },
            localDrag: {
                guard canChangeSelection else { return nil }
                return LocalFileDrag(source: store.location, items: selectedItems)
            }
        )
        .id(item.selectionKey)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func fileActions(for item: DesktopItem, selected: Bool) -> some View {
        let run: (FileCommand, Bool) -> Void = { command, single in
            if single || !selected { select(item, modifiers: []) }
            perform(command)
        }
        Button("Quick Look") { run(.preview, false) }
        Button("Copy") { run(.copy, false) }
        Button("Add to Attachments") { run(.addToShelf, false) }
        if ClipboardFiles.canCopyImage(item) {
            Button("Copy Image") { run(.copyImage, true) }
        }
        Button("Copy Path") { run(.copyPath, false) }
        if !item.isDirectory {
            Button("Open With") { run(.openWith(nil), true) }
        }
        if item.isDownloadPending { Button("Download Now") { run(.download, true) } }
        if store.isNested(item) {
            Button("Show Containing Folder") { run(.showParent, true) }
        } else {
            Button("Rename…") { run(.rename, true) }
            Button("Duplicate") { run(.duplicate, false) }
            Button("Compress to ZIP") { run(.compress, false) }
        }
        if photos.entries.isEmpty && !store.isNested(item) {
            Button("Move to Trash…") {
                if !selected { select(item, modifiers: []) }
                requestTrash()
            }
        }
    }

    private var selectedItems: [DesktopItem] {
        guard !selection.ids.isEmpty else { return [] }
        let current = store.items.filter(selection.contains)
        return current.count == selection.ids.count ? current : []
    }

    private func select(_ item: DesktopItem, modifiers: NSEvent.ModifierFlags) {
        guard canInteract else { return }
        filesAreFocused = true
        focusedAttachment = nil
        selection.select(item, modifiers: modifiers, in: store.items)
    }

    private var selectionIsOpening: Bool {
        !store.openingURLs.isEmpty && selection.ids.contains { store.openingURLs.contains($0.url) }
    }

    private var canChangeSelection: Bool {
        !selection.ids.isEmpty && !selectionIsOpening && !store.isLoading &&
            (!store.filter.includeSubfolders || selection.ids.allSatisfy { $0.url.deletingLastPathComponent().path == store.folderURL?.path })
    }

    private func perform(_ command: FileCommand) {
        guard canInteract, pendingTrash.isEmpty, renaming == nil, marqueeRect == nil else { return }
        let files = selectedItems
        guard let item = files.first else { return }
        switch command {
        case .showParent:
            guard files.count == 1, let parent = store.parentLocation(of: item) else { return }
            Task {
                guard await store.navigate(.branch(parent)) else { return }
                session.resetSearch()
                await store.finishProjection()
                if store.location == parent { revealKey = item.selectionKey }
            }
        case .download:
            guard files.count == 1, item.isDownloadPending, !store.dragURLs(for: files).isEmpty else { return }
            do { try FileManager.default.startDownloadingUbiquitousItem(at: item.url) }
            catch {
                store.reportError(error.localizedDescription)
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            }
        case .duplicate, .compress:
            guard canChangeSelection else { return }
            runOperation(command == .duplicate ? .duplicate : .compress, files: files)
        case .transfer(let destination):
            guard canChangeSelection else { return }
            session.transfer = PendingTransfer(drag: LocalFileDrag(source: store.location, items: files),
                                               destination: destination)
        case .open:
            if files.count == 1 { open(item) }
        case .openWith(let app):
            guard files.count == 1, !item.isDirectory, !selectionIsOpening else { return }
            if let app {
                open(item, application: app)
            } else {
                dismiss()
                session.chooseApplication(for: item)
            }
        case .addToShelf:
            if shelf.add(files) {
                selection = DesktopSelection()
                focusedAttachment = shelf.files.last?.selectionKey
            }
        case .copyImage:
            if files.count == 1 { Task { await store.copyImage(item) } }
        case .rename:
            guard files.count == 1, canChangeSelection else { return }
            editedName = item.url.lastPathComponent
            renaming = item
        case .preview, .copy, .copyPath:
            let urls = store.dragURLs(for: files)
            guard urls.count == files.count else { return }
            if case .preview = command {
                session.preview.present(files) { [weak store] url in
                    store?.dragURLs(for: files).contains(url) == true
                }
                return
            }
            if !FileCommand.copy(urls, pathsOnly: command == .copyPath) {
                store.reportError(String(localized: "Could not copy the selection."))
            }
        }
    }

    private func startNewFolder() {
        guard canInteract, store.folderURL != nil else { return }
        editedName = String(localized: "Untitled Folder")
        creatingFolder = true
    }

    private func dismissNameField() {
        creatingFolder = false
        renaming = nil
    }

    private func renameForm(_ item: DesktopItem?) -> some View {
        VStack(spacing: 12) {
            Text(item == nil ? String(localized: "New Folder") : String(localized: "Rename")).font(.headline)
            RenameField(name: $editedName, isDirectory: item?.isDirectory ?? true,
                        cancel: dismissNameField, submit: { confirmRename(item) })
            HStack {
                Button("Cancel", action: dismissNameField)
                    .keyboardShortcut(.cancelAction)
                Button(item == nil ? String(localized: "Create") : String(localized: "Rename")) { confirmRename(item) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canInteract || editedName.isEmpty || editedName == item?.url.lastPathComponent)
                    .accessibilityIdentifier("desktop.rename.confirm")
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func confirmRename(_ item: DesktopItem?) {
        guard canInteract, renaming == item, !editedName.isEmpty, editedName != item?.url.lastPathComponent else { return }
        let name = editedName
        guard let item else {
            guard creatingFolder else { return }
            creatingFolder = false
            runOperation(.createFolder(name))
            return
        }
        renaming = nil
        Task {
            if let renamed = await store.rename(item, to: name) { select(renamed, modifiers: []) }
        }
    }

    private func selectResults(_ keys: [FileSelectionKey]) {
        let visible = Set(keys).intersection(store.items.compactMap(\.selectionKey))
        guard !visible.isEmpty else { return }
        filesAreFocused = true
        selection = DesktopSelection().marquee(hits: visible, modifiers: [], in: store.items)
    }

    private func runOperation(_ operation: FolderOperation, files: [DesktopItem] = []) {
        let location = store.location
        Task {
            guard location == store.location else { return }
            let result = await store.performFileOperation(operation, on: files)
            if store.location == location { selectResults(result) }
        }
    }

    private func transferForm(_ transfer: PendingTransfer) -> some View {
        VStack(spacing: 12) {
            Text("Copy or Move").font(.headline)
            Text("\(transfer.drag.items.count) items")
            Text(store.title(for: transfer.destination))
                .lineLimit(3).truncationMode(.middle).foregroundStyle(.secondary)
            HStack {
                Button("Cancel") { session.transfer = nil }.keyboardShortcut(.cancelAction)
                Button("Move") { completeTransfer(transfer, operation: .move) }
                    .accessibilityIdentifier("desktop.transfer.move")
                Button("Copy") { completeTransfer(transfer, operation: .copy) }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("desktop.transfer.copy")
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func completeTransfer(_ transfer: PendingTransfer, operation: FolderOperation) {
        guard session.transfer != nil else { return }
        session.transfer = nil
        Task {
            let result = await store.performFileOperation(operation, on: transfer.drag.items,
                                                         from: transfer.drag.source, to: transfer.destination)
            if store.location == transfer.destination { selectResults(result) }
        }
    }

    private func requestTrash() {
        guard photos.entries.isEmpty, canInteract, marqueeRect == nil, canChangeSelection else { return }
        store.invalidateOpenCompletion()
        pendingTrash = selectedItems
    }

    private var trashConfirmation: some View {
        VStack(spacing: 16) {
            Image(systemName: "trash").font(.title).accessibilityHidden(true)
            Text(pendingTrash.count == 1
                 ? String(localized: "Move “\(pendingTrash[0].name)” to the Trash?")
                 : String(localized: "Move \(pendingTrash.count) items to the Trash?"))
                .font(.headline)
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .truncationMode(.middle)
            HStack {
                Button("Cancel") { pendingTrash = [] }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("desktop.trash.cancel")
                Button("Move to Trash", role: .destructive) {
                    let confirmed = pendingTrash
                    pendingTrash = []
                    Task { await store.moveToTrash(confirmed) }
                }
                .accessibilityIdentifier("desktop.trash.confirm")
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyMessage: String {
        if store.isLoading { return String(localized: "Loading files…") }
        if store.folderURL == nil { return String(localized: "Check the folder connection and access permission.") }
        if store.filter.isActive { return String(localized: "No matching files.") }
        return String(localized: "There are no files to display in this folder.")
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .lineLimit(3)
                .help(message)
                .accessibilityLabel(message)
                .accessibilityIdentifier("desktop.error")
            Spacer(minLength: 0)
            Button { store.dismissError() } label: { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .accessibilityLabel("Dismiss Error")
        }
        .padding(12)
    }

    private var hasAttachments: Bool { !shelf.files.isEmpty || !photos.entries.isEmpty }

    private var attachmentFiles: [DesktopItem] {
        session.attachmentFiles(selection: selectedItems)
    }

    private func clearAttachments() {
        shelf.clear()
        photos.clear()
        focusedAttachment = nil
        selection = DesktopSelection()
    }

    private func removeAttachment(_ item: DesktopItem) {
        focusedAttachment = nil
        if shelf.files.isEmpty {
            select(item, modifiers: .command)
        } else {
            shelf.remove(item)
            // Do not let the last removal silently add a browsing selection to Photos.
            if shelf.files.isEmpty { selection = DesktopSelection() }
        }
    }

    private var canExport: Bool {
        canInteract && !store.isLoading && (!selection.ids.isEmpty || hasAttachments)
            && (photos.entries.isEmpty || photos.isReady)
    }

    private func exportSelection() -> [URL] {
        guard canExport else { return [] }
        return session.exportURLs(files: attachmentFiles, expectedCount: selection.ids.count,
                                  includePhotos: !photos.entries.isEmpty)
    }

    private func previewAttachments() {
        guard canExport else { return }
        let files = attachmentFiles
        let items = files + photos.entries.compactMap(\.previewItem)
        let urls = session.exportURLs(files: files, expectedCount: selection.ids.count,
                                      includePhotos: !photos.entries.isEmpty, forPreview: true)
        guard !urls.isEmpty, urls == items.map(\.url) else { return }
        let index = items.firstIndex { $0.selectionKey == focusedAttachment } ?? 0
        let staged = !shelf.files.isEmpty
        session.preview.present(items, startingAt: index) { [weak session, weak store] url in
            guard let session else { return false }
            if session.photos.entries.contains(where: { $0.previewItem?.url == url }) {
                guard session.photos.validatedURLs()?.contains(url) == true else { return false }
                session.photos.markExported(url)
                return true
            }
            return staged ? session.shelf.validatedURLs()?.contains(url) == true
                : store?.dragURLs(for: files).contains(url) == true
        }
    }

    private var compactPath: Bool {
        popoverSize.size.height < 340 && (store.errorMessage != nil || (session.searchVisible && hasAttachments))
    }

    @ViewBuilder private var pathBar: some View {
        if let folder = store.folderURL {
            FolderPathBar(folder: folder, depth: store.location.path.count, width: popoverSize.size.width,
                          compact: compactPath, navigate: navigate)
                .id(folder)
                .disabled(!store.canNavigate || marqueeRect != nil)
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if popoverSize.resizesFromLeadingEdge { resizeHandle }
            if store.hasConnection {
                let folderAction = !store.favorites.isEmpty || store.location != FolderLocation()
                    ? String(localized: "Change Main Folder…")
                    : (store.folderURL == nil ? String(localized: "Reconnect Folder…") : String(localized: "Change Folder…"))
                Button(action: chooseFolder) {
                    ViewThatFits(in: .horizontal) {
                        Text(folderAction).fixedSize()
                        Image(systemName: "folder.badge.gearshape")
                    }
                }
                    .accessibilityLabel(folderAction)
                    .help(folderAction)
                    .disabled(!canInteract)
                    .accessibilityIdentifier("desktop.reconnect")
            }
            Spacer(minLength: 0)
            if compactPath { pathBar }
            PhotoSourceMenu(choose: session.choosePhotos)
                .disabled(!canInteract)
            SystemShareButton(enabled: canExport,
                              attachmentCount: hasAttachments ? (shelf.files.isEmpty ? selection.ids.count : shelf.files.count) + photos.entries.count : nil) {
                session.sharing.present(exportSelection(), from: $0)
            }
            .frame(width: 23, height: 23)
            #if !APP_STORE
            Menu {
                Button("Check for Updates…") {
                    dismiss()
                    updateController.checkForUpdates()
                }
                .disabled(!updateController.canCheckForUpdates)
                Divider()
                Toggle("Automatically Check for Updates", isOn: Binding(
                    get: { updateController.automaticallyChecksForUpdates },
                    set: { updateController.setAutomaticallyChecksForUpdates($0) }
                ))
                Toggle("Automatically Download and Install", isOn: Binding(
                    get: { updateController.automaticallyDownloadsUpdates },
                    set: { updateController.setAutomaticallyDownloadsUpdates($0) }
                ))
                .disabled(!updateController.automaticallyChecksForUpdates)
            } label: {
                Text(updateController.availableUpdateVersion == nil ? String(localized: "App Updates") : String(localized: "Update Available"))
                    .font(.system(size: 11))
            }
            .menuStyle(.borderlessButton)
            .controlSize(.mini)
            .font(.system(size: 11))
            .fixedSize()
            .help("Folder In Bar updates and automatic update settings")
            .accessibilityLabel("App Updates")
            .accessibilityIdentifier("desktop.updates")
            #endif
            if !popoverSize.resizesFromLeadingEdge { resizeHandle }
        }
        .font(.caption)
        .buttonStyle(.borderless)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private var settingsMenu: some View {
        Menu {
            if store.hasConnection {
                Button("New Folder…") { startNewFolder() }
                    .disabled(!canInteract || store.folderURL == nil || store.isLoading)
                    .accessibilityIdentifier("desktop.new-folder")
                let recent = store.recentFolders
                if !recent.isEmpty {
                    Menu("Recent Folders") {
                        ForEach(recent.indices, id: \.self) { index in
                            Button(store.title(for: recent[index])) { navigate(.recent(recent[index])) }
                        }
                    }
                    .accessibilityIdentifier("desktop.recent")
                }
                Divider()
            }
            Menu("Icon Size") {
                ForEach(DesktopIconSize.allCases, id: \.self) { size in
                    Toggle(size.title, isOn: Binding(
                        get: { iconSize == size },
                        set: { if $0 { store.iconSize = size } }
                    ))
                    .accessibilityIdentifier("desktop.icon-size.\(size.rawValue)")
                }
            }
            .accessibilityIdentifier("desktop.icon-size")
            Toggle("Remember View by Folder", isOn: $store.rememberFolderSettings)
                .disabled(!store.canNavigate || store.isLoading)
                .accessibilityIdentifier("desktop.folder-views")
            Toggle("Start in Last Folder", isOn: $store.restoreLastFolder)
                .disabled(!store.canNavigate)
                .accessibilityIdentifier("desktop.restore-folder")
            if store.hasConnection {
                Toggle("Show Hidden Files", isOn: Binding(
                    get: { store.showHiddenFiles },
                    set: { _ in Task { await store.toggleHiddenFiles() } }
                ))
                .disabled(!store.canNavigate || store.isLoading)
                .accessibilityIdentifier("desktop.hidden")
                Button("Paste") { Task { await store.pasteFiles() } }
                    .disabled(!canInteract || searching || store.isLoading || store.folderURL == nil)
                    .accessibilityIdentifier("desktop.paste")
            }
            Divider()
            Button("Keyboard Shortcut…") { session.shortcut.present() }
                .accessibilityIdentifier("desktop.shortcut")
            Toggle("Show Icon in Dock", isOn: Binding(
                get: { dockIconController.showsIcon },
                set: { dockIconController.setShowsIcon($0) }
            ))
            .accessibilityIdentifier("desktop.show-in-dock")
            Divider()
            Toggle(loginItemController.status == .requiresApproval
                   ? String(localized: "Launch at Login (Approval Required)") : String(localized: "Launch at Login"), isOn: Binding(
                get: { loginItemController.isRegistered },
                set: { loginItemController.setEnabled($0) }
            ))
            .disabled(!loginItemController.allowsChanges)
            .accessibilityIdentifier("desktop.login-at-launch")
            if loginItemController.status == .requiresApproval {
                Text("Allow this app in System Settings to launch at login.")
                Button("Open Login Item Settings…") {
                    dismiss()
                    loginItemController.openSystemSettings()
                }
            }
            #if APP_STORE
            Divider()
            Link("Privacy Policy", destination: URL(string: "https://mindw96.github.io/DesktopButton/privacy.html")!)
                .accessibilityIdentifier("desktop.privacy")
            Link("Help & Support", destination: URL(string: "https://mindw96.github.io/DesktopButton/support.html")!)
                .accessibilityIdentifier("desktop.support")
            #endif
            Divider()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q", modifiers: .command)
                .accessibilityIdentifier("desktop.quit")
        } label: {
            Image(systemName: "gearshape").frame(width: 22, height: 24)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Settings")
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("desktop.settings")
    }

    private var resizeHandle: some View {
        Image(systemName: popoverSize.resizesFromLeadingEdge
              ? "arrow.up.right.and.arrow.down.left" : "arrow.up.left.and.arrow.down.right")
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .frame(width: 22, height: 22)
            .contentShape(Rectangle())
            .help("Drag the corner to adjust the window width and height.")
            .overlay { ResizeGrip(size: popoverSize).accessibilityHidden(true) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Resize Window")
            .accessibilityValue(String(localized: "Width \(Int(popoverSize.size.width)), height \(Int(popoverSize.size.height))"))
            .accessibilityIdentifier("desktop.resize")
            .accessibilityAction(named: "Increase Width") { adjustSize(width: 40) }
            .accessibilityAction(named: "Decrease Width") { adjustSize(width: -40) }
            .accessibilityAction(named: "Increase Height") { adjustSize(height: 40) }
            .accessibilityAction(named: "Decrease Height") { adjustSize(height: -40) }
    }

    private func adjustSize(width: CGFloat = 0, height: CGFloat = 0) {
        popoverSize.resize(to: CGSize(width: popoverSize.size.width + width,
                                     height: popoverSize.size.height + height))
        popoverSize.save()
    }

    private func focusResults() {
        guard canInteract else { return }
        searching = false
        filesAreFocused = true
        initialLead = selection.returnFallback(in: store.items, hasPhotos: hasAttachments)
        if let target = selection.visibleLead(in: store.items) ?? initialLead { spokenFile = target }
    }

    private func scrollToResult(_ scroll: ScrollViewProxy) {
        if let lead = selection.visibleLead(in: store.items) {
            scroll.scrollTo(lead.url)
        } else if let first = store.items.first {
            scroll.scrollTo(first.id, anchor: .top)
        }
    }

    private func closeSearch() {
        session.apply(FolderFilter())
        session.searchVisible = false
        searching = false
        filesAreFocused = true
    }

    private func escape() {
        if popoverSize.finishDrag(commit: false) { return }
        if session.transfer != nil { session.transfer = nil }
        else if creatingFolder { creatingFolder = false }
        else if renaming != nil { renaming = nil }
        else if !pendingTrash.isEmpty { pendingTrash = [] }
        else if session.searchVisible && store.hasConnection {
            if session.filter.query.isEmpty { closeSearch() }
            else {
                var next = session.filter
                next.query = ""
                session.apply(next)
            }
        } else { dismiss() }
    }

    private func chooseFolder() {
        guard store.canNavigate else { return }
        dismiss()
        Task {
            if await store.chooseFolder() { session.resetSearch() }
            session.reopen?()
        }
    }

    private func addFavorite() {
        guard store.canNavigate else { return }
        dismiss()
        Task {
            if await store.chooseFavorite() { session.resetSearch() }
            session.reopen?()
        }
    }

    private func removeFavorite(_ id: String) {
        Task {
            if await store.removeFavorite(id: id) { session.resetSearch() }
        }
    }

    private func navigate(_ destination: FolderDestination) {
        guard pendingTrash.isEmpty, marqueeRect == nil else { return }
        Task {
            var reopen = false
            let moved = await store.navigate(destination) {
                reopen = true
                dismiss()
            }
            if moved {
                session.resetSearch()
                filesAreFocused = true
            }
            if reopen { session.reopen?() }
        }
    }

    private func open(_ item: DesktopItem, application: URL? = nil) {
        guard canInteract else { return }
        if item.isDirectory {
            navigate(.child(item))
            return
        }
        let originalSelection = selection.ids
        Task {
            if await store.open(item, with: application), !session.isPinned, selection.ids == originalSelection { dismiss() }
        }
    }

    private func openSelection() {
        guard !searching, canInteract, pendingTrash.isEmpty, marqueeRect == nil else { return }
        if filesAreFocused, selection.ids.isEmpty, let initialLead, let first = store.items.first,
           first.selectionKey == initialLead, !hasAttachments { select(first, modifiers: []) }
        if selection.ids.count == 1, let item = selectedItems.first { open(item) }
    }

    private func moveSelection(_ direction: MoveCommandDirection) {
        guard renaming == nil, !searching, canInteract, pendingTrash.isEmpty, marqueeRect == nil else { return }
        let current = (selection.lead ?? initialLead).flatMap { lead in store.items.firstIndex { $0.selectionKey == lead } }
        guard let next = layout.selectionIndex(from: current, direction: direction,
                                               itemCount: store.items.count,
                                               columnCount: gridColumnCount) else { return }
        select(store.items[next], modifiers: NSEvent.modifierFlags.intersection(.shift))
        spokenFile = selection.lead
    }
}

// Keep the same responder through popover layout changes and intercept Esc only during a drag.
struct ResizeGrip: NSViewRepresentable {
    let size: PopoverSize

    func makeNSView(context: Context) -> Grip { Grip() }
    func updateNSView(_ view: Grip, context: Context) { view.model = size }

    final class Grip: NSView {
        weak var model: PopoverSize?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let model, let window else { return }
            model.beginDrag(at: NSEvent.mouseLocation)
            var commit = false
            // Read Escape in the same tracking loop as mouse-up, before the popover can dismiss.
            window.trackEvents(matching: [.leftMouseDragged, .leftMouseUp, .keyDown],
                               timeout: 0.25, mode: .eventTracking) { event, stop in
                guard let event else {
                    if !window.isKeyWindow || NSEvent.pressedMouseButtons & 1 == 0 { stop.pointee = true }
                    return
                }
                switch event.type {
                case .leftMouseDragged:
                    model.drag(to: NSEvent.mouseLocation)
                case .leftMouseUp:
                    commit = true
                    stop.pointee = true
                case .keyDown where event.keyCode == 53:
                    stop.pointee = true
                default:
                    NSApp.sendEvent(event)
                }
            }
            model.finishDrag(commit: commit)
        }
    }
}

private struct DesktopItemRow: View {
    let item: DesktopItem
    let detail: String?
    let isOpening: Bool
    let iconSize: CGFloat
    var body: some View {
        HStack(spacing: 10) {
            DesktopFileIcon(item: item, size: iconSize)
            Text(item.name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            if let detail, !detail.isEmpty {
                Text(verbatim: detail)
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.tail).frame(maxWidth: 98, alignment: .trailing)
                    .layoutPriority(-1)
            }
            if isOpening {
                ProgressView().controlSize(.small)
            } else if item.isDirectory {
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: max(30, iconSize + 6), alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct DesktopItemTile: View {
    let item: DesktopItem
    let isOpening: Bool
    let iconSize: CGFloat
    let revision: Int

    var body: some View {
        VStack(spacing: 6) {
            FileThumbnail(item: item, size: iconSize, revision: revision) {
                DesktopFileIcon(item: item, size: iconSize)
            }
            .overlay {
                if isOpening { ProgressView().controlSize(.small) }
            }
            Text(item.name)
                .font(.caption)
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .top)
        }
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: iconSize + 50, maxHeight: iconSize + 50)
        .contentShape(Rectangle())
    }
}

private struct DesktopFileIcon: View {
    let item: DesktopItem
    let size: CGFloat
    @State private var icon: NSImage?

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon).resizable().interpolation(.high)
            } else {
                Image(systemName: item.isDirectory ? "folder" : "doc").resizable().scaledToFit()
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottomTrailing) {
            if item.isDownloadPending { CloudDownloadBadge() }
        }
        .accessibilityHidden(true)
        .task(id: item.selectionKey) { icon = NSWorkspace.shared.icon(forFile: item.url.path) }
    }
}

struct DesktopSelection {
    private(set) var ids: Set<FileSelectionKey> = []
    private(set) var lead: FileSelectionKey?
    private var anchor: FileSelectionKey?

    func contains(_ item: DesktopItem) -> Bool {
        item.selectionKey.map(ids.contains) == true
    }

    func returnFallback(in items: [DesktopItem], hasPhotos: Bool) -> FileSelectionKey? {
        guard ids.isEmpty, !hasPhotos else { return nil }
        return items.first?.selectionKey
    }

    // Filtering can update the scroll view before the selection has reconciled.
    func visibleLead(in items: [DesktopItem]) -> FileSelectionKey? {
        guard !ids.isEmpty else { return nil }
        if let lead, items.contains(where: { $0.selectionKey == lead }) { return lead }
        return items.first(where: contains)?.selectionKey
    }

    mutating func select(_ item: DesktopItem, modifiers: NSEvent.ModifierFlags, in items: [DesktopItem]) {
        guard let id = item.selectionKey else { return }
        if modifiers.contains(.shift), let anchor,
           let start = items.firstIndex(where: { $0.selectionKey == anchor }),
           let end = items.firstIndex(where: { $0.selectionKey == id }) {
            let range = items[min(start, end)...max(start, end)].compactMap(\.selectionKey)
            if modifiers.contains(.command) { ids.formUnion(range) } else { ids = Set(range) }
            lead = id
        } else if modifiers.contains(.command), ids.remove(id) != nil {
            lead = items.first(where: contains)?.selectionKey
            anchor = lead
        } else {
            if modifiers.contains(.command) { ids.insert(id) } else { ids = [id] }
            anchor = id
            lead = id
        }
    }

    func marquee(hits: Set<FileSelectionKey>, modifiers: NSEvent.ModifierFlags, in items: [DesktopItem]) -> DesktopSelection {
        var result = self
        if modifiers.contains(.command) { result.ids.formSymmetricDifference(hits) }
        else if modifiers.contains(.shift) { result.ids.formUnion(hits) }
        else { result.ids = hits }
        result.restoreLeadAndAnchor(in: items)
        return result
    }

    mutating func selectAll(in items: [DesktopItem]) {
        ids = Set(items.compactMap(\.selectionKey))
        restoreLeadAndAnchor(in: items)
        anchor = lead
    }

    mutating func reconcile(with items: [DesktopItem]) {
        ids.formIntersection(items.compactMap(\.selectionKey))
        restoreLeadAndAnchor(in: items)
    }

    private mutating func restoreLeadAndAnchor(in items: [DesktopItem]) {
        if lead.map(ids.contains) != true { lead = ids.isEmpty ? nil : items.first(where: contains)?.selectionKey }
        if anchor.map(ids.contains) != true { anchor = lead }
    }
}

// SwiftUI's onDrag exposes a single provider. AppKit publishes a separate file URL per selection.
struct FilePointerSurface: NSViewRepresentable {
    let clicked: (NSEvent.ModifierFlags, Int) -> Void
    let dragURLs: (NSEvent.ModifierFlags) -> [URL]
    let showContext: () -> Void
    let requestTrash: () -> Void
    var canTrash = true
    var fileMenu: ((PointerView) -> NSMenu?)?
    var shareItem: (() -> NSMenuItem?)?
    var reveal: (() -> Void)?
    var showsGrabCursor = false
    var localDrag: (() -> LocalFileDrag?)?

    func makeNSView(context: Context) -> PointerView { PointerView() }
    func updateNSView(_ view: PointerView, context: Context) {
        view.actions = context.environment.isEnabled ? self : nil
    }

    static func draggingItems(for urls: [URL], at point: NSPoint) -> [NSDraggingItem] {
        let frame = NSRect(x: point.x - 16, y: point.y - 16, width: 32, height: 32)
        return urls.enumerated().map { index, url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            // Show three icons in the pile while publishing a file URL for every item.
            let image = index < 3 ? NSWorkspace.shared.icon(forFile: url.path) : nil
            item.setDraggingFrame(frame, contents: image)
            return item
        }
    }

    final class PointerView: NSView, NSDraggingSource {
        private(set) var localDrag: LocalFileDrag?
        var actions: FilePointerSurface? {
            didSet {
                if actions == nil { press = nil }
                if oldValue?.showsGrabCursor != actions?.showsGrabCursor {
                    window?.invalidateCursorRects(for: self)
                    needsDisplay = true
                }
            }
        }
        private var press: NSEvent? { didSet { needsDisplay = true } }
        private var hovering = false { didSet { needsDisplay = true } }
        private var tracking: NSTrackingArea?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            guard tracking == nil else { return }
            let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .mouseEnteredAndExited, .activeInKeyWindow],
                                      owner: self, userInfo: nil)
            addTrackingArea(area)
            tracking = area
        }

        override func resetCursorRects() {
            super.resetCursorRects()
            if actions?.showsGrabCursor == true { addCursorRect(visibleRect, cursor: .openHand) }
        }

        override func mouseEntered(with event: NSEvent) { hovering = true }
        override func mouseExited(with event: NSEvent) { hovering = false }

        override func draw(_ dirtyRect: NSRect) {
            guard actions != nil, press != nil || hovering else { return }
            NSColor.labelColor.withAlphaComponent(press == nil ? 0.06 : 0.14).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 5, yRadius: 5).fill()
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            if actions != nil { press = event }
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil { press = nil; hovering = false }
            super.viewWillMove(toWindow: newWindow)
        }

        override func mouseUp(with event: NSEvent) {
            guard let press else { return }
            self.press = nil
            if bounds.contains(convert(event.locationInWindow, from: nil)) {
                actions?.clicked(press.modifierFlags, press.clickCount)
            }
        }

        override func mouseDragged(with event: NSEvent) {
            guard let press else { return }
            let start = press.locationInWindow
            let current = event.locationInWindow
            guard hypot(current.x - start.x, current.y - start.y) >= 4 else { return }
            self.press = nil
            hovering = false
            guard let urls = actions?.dragURLs(press.modifierFlags), !urls.isEmpty else { return }
            localDrag = actions?.localDrag?()
            let draggingItems = FilePointerSurface.draggingItems(for: urls, at: convert(current, from: nil))
            let session = beginDraggingSession(with: draggingItems, event: event, source: self)
            session.draggingFormation = .pile
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            .copy
        }

        func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }

        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            localDrag = nil
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            actions?.showContext()
            let menu = actions?.fileMenu?(self) ?? NSMenu()
            if actions?.reveal != nil {
                let reveal = menu.addItem(withTitle: String(localized: "Show in Finder"),
                                          action: #selector(showInFinder), keyEquivalent: "")
                reveal.target = self
            }
            if let share = actions?.shareItem?() { menu.addItem(share) }
            if actions?.canTrash == true {
                if !menu.items.isEmpty { menu.addItem(.separator()) }
                let trash = menu.addItem(withTitle: String(localized: "Move to Trash…"),
                                         action: #selector(requestTrash), keyEquivalent: "")
                trash.target = self
            }
            return menu.items.isEmpty ? nil : menu
        }

        @objc private func showInFinder() {
            guard window != nil else { return }
            actions?.reveal?()
        }

        @objc private func requestTrash() {
            guard window != nil, actions?.canTrash == true else { return }
            actions?.requestTrash()
        }
    }
}
