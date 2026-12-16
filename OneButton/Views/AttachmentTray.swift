import SwiftUI

struct PhotoSourceMenu: View {
    let choose: (PhotoCategory) -> Void

    var body: some View {
        Menu {
            Button("All Photos…") { choose(.images) }
                .accessibilityIdentifier("desktop.photos.all")
            Button("Screenshots…") { choose(.screenshots) }
            if #available(macOS 27.3, *) {
                Divider()
                Button("Landscape Photos…") { choose(.landscape) }
                Button("Portrait Photos…") { choose(.portrait) }
            }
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
    @ObservedObject var photos: PhotoAttachments
    let files: [DesktopItem]
    let canExport: Bool
    let removeFile: (DesktopItem) -> Void
    let clear: () -> Void
    let dragURLs: () -> [URL]

    var body: some View {
        VStack(spacing: 5) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 6) {
                    ForEach(files) { item in
                        token(name: item.name, remove: { removeFile(item) }) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                                .resizable().scaledToFit()
                        }
                    }
                    ForEach(photos.entries) { entry in
                        token(name: entry.name, remove: { photos.remove(entry.id) }) {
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
            HStack(spacing: 8) {
                if photos.entries.contains(where: \.failed) {
                    Label("Retry or remove failed photos.", systemImage: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                } else if !photos.isReady {
                    let loaded = photos.entries.filter { !$0.isLoading }.count
                    Text("Preparing photos \(loaded)/\(photos.entries.count)")
                        .foregroundStyle(.secondary)
                } else {
                    Label("Drag together (\(files.count + photos.entries.count))", systemImage: "hand.draw")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 9)
                        .frame(height: 23)
                        .foregroundStyle(Color.accentColor)
                        .background(Color.accentColor.opacity(0.13), in: Capsule())
                        .overlay {
                            FilePointerSurface(clicked: { _,_ in }, dragURLs: { _ in dragURLs() },
                                               showContext: {}, requestTrash: {}, canTrash: false)
                                .accessibilityHidden(true)
                        }
                        .accessibilityIdentifier("desktop.attachments.drag")
                        .opacity(canExport ? 1 : 0.5)
                        .allowsHitTesting(canExport)
                }
                Spacer(minLength: 2)
                Button("Clear All", action: clear)
                    .accessibilityIdentifier("desktop.attachments.clear")
            }
            .frame(height: 23)
        }
        .buttonStyle(.borderless)
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func token<Icon: View>(name: String, remove: @escaping () -> Void,
                                   @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 4) {
            icon().frame(width: 21, height: 21).clipShape(RoundedRectangle(cornerRadius: 4))
            Text(name).lineLimit(1).truncationMode(.middle).frame(maxWidth: 86)
            Button(action: remove) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                .accessibilityLabel("Remove \(name) from attachments")
        }
        .padding(4)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        .help(name)
    }
}
