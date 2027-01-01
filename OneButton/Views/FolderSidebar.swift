import SwiftUI
import UniformTypeIdentifiers

private struct FavoriteDrag: Codable, Transferable {
    let sidebar: UUID
    let id: String
    let order: [String]

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: UTType(exportedAs: "com.onebutton.desktop.favorite"))
            .visibility(.ownProcess)
    }
}

struct FolderSidebar: View {
    @ObservedObject var store: DesktopStore
    let navigate: (FolderDestination) -> Void
    let add: () -> Void
    let remove: (String) -> Void
    @State private var expanded = true
    @State private var openFolders: Set<FileIdentity> = []
    @State private var sidebar = UUID()
    @State private var dropTarget: String?

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    section("Main Folder")
                    row(store.primaryName ?? String(localized: "Main Folder"), symbol: "house",
                        selected: store.location.favoriteID == nil, action: { navigate(.root(nil)) })
                        .accessibilityIdentifier("desktop.primary")
                        .background { DropSite(location: FolderLocation()) }

                    HStack {
                        section("Favorites")
                        Spacer(minLength: 0)
                        Button(action: add) {
                            Image(systemName: "plus").frame(width: 22, height: 22)
                        }
                        .buttonStyle(.borderless)
                        .help("Add to Favorites")
                        .accessibilityLabel("Add to Favorites")
                        .accessibilityIdentifier("desktop.favorite.add")
                    }
                    .padding(.top, 4)
                    let order = store.favorites.map(\.id)
                    ForEach(Array(store.favorites.enumerated()), id: \.element.id) { index, favorite in
                        favoriteRow(favorite, at: index, order: order)
                    }

                    if !store.location.path.isEmpty || !store.subfolders.isEmpty {
                        Divider().padding(.vertical, 4)
                        Button { expanded.toggle() } label: {
                            HStack {
                                section("Folders")
                                Spacer(minLength: 0)
                                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22, height: 22)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(expanded ? Text("Collapse Folders") : Text("Expand Folders"))
                        .accessibilityIdentifier("desktop.tree")
                        if expanded {
                            FolderBranch(store: store, parent: FolderLocation(favoriteID: store.location.favoriteID),
                                         openFolders: $openFolders, navigate: navigate)
                                .id(store.treeRevision)
                        }
                    }
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 7)
            }
            .onAppear { openFolders = currentBranch }
            .onChange(of: store.location) { location in
                expanded = true
                openFolders.formUnion(currentBranch)
                if let current = location.path.last { scroll.scrollTo(current.identity, anchor: .center) }
            }
            .onChange(of: store.treeRootID) { _ in
                expanded = true
                openFolders = currentBranch
            }
        }
        .background(.bar)
        .disabled(!store.canNavigate)
    }

    private var currentBranch: Set<FileIdentity> {
        Set(store.location.path.dropLast(store.subfolders.isEmpty ? 1 : 0).map(\.identity))
    }

    private func favoriteRow(_ favorite: FavoriteFolder, at index: Int, order: [String]) -> some View {
        let id = favorite.id
        return row(favorite.name, symbol: "star", selected: store.location.favoriteID == id) {
            navigate(.root(id))
        }
        .help(favorite.path)
        .accessibilityHint(favorite.path)
        .accessibilityIdentifier("desktop.favorite.\(favorite.name)")
        .background { DropSite(location: FolderLocation(favoriteID: id)) }
        .contextMenu {
            moveActions(id, at: index, order: order)
            if order.count > 1 { Divider() }
            Button("Remove from Favorites") { remove(id) }
        }
        .accessibilityActions {
            moveActions(id, at: index, order: order)
            Button("Remove from Favorites") { remove(id) }
        }
        .draggable(FavoriteDrag(sidebar: sidebar, id: id, order: order))
        .dropDestination(for: FavoriteDrag.self) { moves, _ in
            guard moves.count == 1, let move = moves.first, move.sidebar == sidebar, move.order == order else { return false }
            return store.moveFavorite(id: move.id, to: index, order: order)
        } isTargeted: { targeted in
            if targeted { dropTarget = id }
            else if dropTarget == id { dropTarget = nil }
        }
        .overlay {
            if dropTarget == id {
                RoundedRectangle(cornerRadius: 5).stroke(Color.accentColor, lineWidth: 1.5).allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder private func moveActions(_ id: String, at index: Int, order: [String]) -> some View {
        if index > 0 {
            Button("Move Up") { store.moveFavorite(id: id, to: index - 1, order: order) }
        }
        if index + 1 < order.count {
            Button("Move Down") { store.moveFavorite(id: id, to: index + 1, order: order) }
        }
    }

    private func section(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 5)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ title: String, symbol: String, selected: Bool,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .foregroundStyle(.tint)
                    .frame(width: 15)
                Text(title)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .fontWeight(selected ? .semibold : .regular)
            }
            .font(.callout)
            .padding(.leading, 6)
            .padding(.trailing, 4)
            .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(selected ? Color.accentColor.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 5))
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct FolderBranch: View {
    @ObservedObject var store: DesktopStore
    let parent: FolderLocation
    @Binding var openFolders: Set<FileIdentity>
    let navigate: (FolderDestination) -> Void
    @State private var children: [FolderStep]?
    @State private var failed = false

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 2) {
            if let children {
                if children.isEmpty {
                    Text("No Subfolders")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 16)
                }
                ForEach(children, id: \.identity) { step in
                    let folder = FolderLocation(favoriteID: parent.favoriteID, path: parent.path + [step])
                    let current = folder == store.location
                    let open = openFolders.contains(step.identity)
                    HStack(spacing: 0) {
                        Button {
                            if open { openFolders.remove(step.identity) }
                            else { openFolders.insert(step.identity) }
                        } label: {
                            Image(systemName: open ? "chevron.down" : "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 17, height: 24)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(open ? Text("Collapse \(step.name)") : Text("Expand \(step.name)"))
                        .accessibilityIdentifier("desktop.disclosure.\(step.name)")
                        Button { navigate(.branch(folder)) } label: {
                            HStack(spacing: 4) {
                                Image(systemName: current ? "folder.fill" : "folder").foregroundStyle(.tint)
                                Text(step.name).lineLimit(1).truncationMode(.middle)
                                    .fontWeight(current ? .semibold : .regular)
                            }
                            .font(.callout)
                            .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .help(step.name)
                        .accessibilityLabel(step.name)
                        .accessibilityAddTraits(current ? .isSelected : [])
                        .accessibilityIdentifier("desktop.child.\(step.name)")
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, CGFloat(min(parent.path.count, 3)) * 8)
                    .padding(.trailing, 4)
                    .background(current ? Color.accentColor.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 5))
                    .id(step.identity)
                    .background { DropSite(location: folder) }
                    if open {
                        FolderBranch(store: store, parent: folder, openFolders: $openFolders, navigate: navigate)
                    }
                }
            } else if failed {
                Text("Folder Unavailable").font(.caption).foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .task(id: parent == store.location ? store.currentFolderRevision : nil) {
            guard children == nil || parent == store.location else { return }
            do {
                let result = try await store.folders(in: parent)
                if !Task.isCancelled { children = result; failed = false }
            } catch {
                if !Task.isCancelled { children = nil; failed = true }
            }
        }
    }
}
