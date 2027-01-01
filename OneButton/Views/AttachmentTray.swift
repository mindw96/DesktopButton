import SwiftUI

struct PhotoSourceMenu: View {
    let choose: (PhotoCategory) -> Void

    var body: some View {
        Menu {
            Button("All Photos…") { choose(.images) }
                .accessibilityIdentifier("desktop.photos.all")
            Button("Screenshots…") { choose(.screenshots) }
            #if !LEGACY_PHOTOS_SDK
            if #available(macOS 27.3, *) {
                Divider()
                Button("Landscape Photos…") { choose(.landscape) }
                Button("Portrait Photos…") { choose(.portrait) }
            }
            #endif
        } label: {
            Image(systemName: "photo.badge.plus").frame(width: 22, height: 22)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Add from Photos")
        .help("Add from Photos")
        .accessibilityIdentifier("desktop.photos")
    }
}

struct AttachmentTray: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @ObservedObject var photos: PhotoAttachments
    let files: [DesktopItem]
    let invalid: Set<FileSelectionKey>
    let revision: Int
    let canExport: Bool
    @Binding var focus: FileSelectionKey?
    let preview: () -> Void
    let removeFile: (DesktopItem) -> Void
    let clear: () -> Void
    let dragURLs: () -> [URL]

    private var dragHelp: String {
        String(localized: "Drag all attachments to another app, or use Share.")
    }

    @ViewBuilder private func dragSurface(_ key: FileSelectionKey? = nil) -> some View {
        if canExport {
            FilePointerSurface(clicked: { _, clicks in
                guard let key else { return }
                focus = key
                if clicks == 2 { preview() }
            }, dragURLs: { _ in dragURLs() },
                               showContext: {}, requestTrash: {}, canTrash: false, showsGrabCursor: true)
                .accessibilityHidden(true)
        }
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                if photos.entries.contains(where: \.failed) {
                    Label("Retry or remove failed photos.", systemImage: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if !photos.entries.isEmpty && !photos.isReady {
                    let loaded = photos.entries.filter { !$0.isLoading }.count
                    Text("Preparing photos \(loaded)/\(photos.entries.count)")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "circle.grid.3x3.fill")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text("Drag together (\(files.count + photos.entries.count))")
                            .fontWeight(.semibold).fixedSize()
                        FileSizeLabel(items: files + photos.entries.compactMap(\.previewItem), revision: revision)
                    }
                    .foregroundStyle(canExport ? .primary : .secondary)
                    .frame(maxWidth: .infinity, minHeight: 23, alignment: .leading)
                    .overlay { dragSurface() }
                    .help(canExport ? dragHelp : "")
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(Text(canExport ? dragHelp : ""))
                    .accessibilityIdentifier("desktop.attachments.drag")
                    .disabled(!canExport)
                }
                Button(action: preview) {
                    Image(systemName: "eye").frame(width: 22, height: 22)
                }
                .disabled(!canExport)
                .help("Preview Attachments")
                .accessibilityLabel("Preview Attachments")
                .accessibilityIdentifier("desktop.attachments.preview")
                Button("Clear All", action: clear)
                    .fixedSize()
                    .accessibilityIdentifier("desktop.attachments.clear")
            }
            .frame(height: 23)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 6) {
                    ForEach(files) { item in
                        let unavailable = item.selectionKey.map(invalid.contains) == true
                        token(name: item.name, key: item.selectionKey, source: item.url.path,
                              remove: { removeFile(item) }) {
                            if unavailable {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                                    .accessibilityLabel("Unavailable")
                            } else if item.isHidden {
                                Image(systemName: "eye.slash").accessibilityLabel("Hidden")
                            } else {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                                    .resizable().scaledToFit()
                            }
                        }
                    }
                    ForEach(photos.entries) { entry in
                        token(name: entry.name, key: entry.previewItem?.selectionKey, source: entry.name,
                              remove: { focus = nil; photos.remove(entry.id) }) {
                            if entry.failed {
                                Button { photos.retry(entry.id) } label: {
                                    Image(systemName: "arrow.clockwise.circle.fill").foregroundStyle(.orange)
                                }
                                .help("Retry")
                                .accessibilityLabel("Retry")
                            } else if let preview = entry.preview {
                                Image(nsImage: preview).resizable().scaledToFill()
                            } else if entry.isLoading {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "photo")
                            }
                        }
                    }
                }
            }
            .frame(height: 29)
        }
        .buttonStyle(.borderless)
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background {
            if reduceTransparency || contrast == .increased {
                Color(nsColor: .controlBackgroundColor)
            } else {
                Rectangle().fill(.thinMaterial)
            }
        }
    }

    private func token<Icon: View>(name: String, key: FileSelectionKey?, source: String,
                                   remove: @escaping () -> Void,
                                   @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 4) {
            HStack(spacing: 4) {
                icon().frame(width: 21, height: 21).clipShape(RoundedRectangle(cornerRadius: 4))
                Text(name).lineLimit(1).truncationMode(.middle).frame(maxWidth: 86)
            }
            .overlay { dragSurface(key) }
            .help(canExport ? source + "\n" + dragHelp : source)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("desktop.attachment.\(name)")
            .accessibilityHint(source)
            .accessibilityAction(named: "Quick Look") {
                if let key, canExport { focus = key; preview() }
            }
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    .frame(width: 20, height: 21)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Remove \(name) from attachments")
        }
        .padding(4)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            if let key, key == focus {
                RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
        }
    }
}
