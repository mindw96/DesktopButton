import AppKit
import SwiftUI

struct FolderPathBar: View {
    let folder: URL
    let depth: Int
    let width: CGFloat
    let compact: Bool
    let navigate: (FolderDestination) -> Void
    @State private var parts: [Part] = []
    @State private var hovered: Int?

    struct Part: Identifiable {
        let id: Int
        let url: URL
        let name: String
        let icon: NSImage
    }

    static func parent(of url: URL) -> URL? {
        let parent = url.deletingLastPathComponent()
        return url.path == "/" || parent.path == "/Volumes" || parent.path == url.path ? nil : parent
    }

    // Zero is the connected folder. Negative depths may require a new sandbox grant.
    static func path(to folder: URL, depth: Int) -> [Part] {
        var url = folder
        var result: [Part] = []
        while true {
            let parent = parent(of: url)
            let volumeName = parent == nil ? try? url.resourceValues(forKeys: [.volumeLocalizedNameKey]).volumeLocalizedName : nil
            result.append(Part(id: depth - result.count, url: url,
                               name: volumeName ?? FileManager.default.displayName(atPath: url.path),
                               icon: NSWorkspace.shared.icon(forFile: url.path)))
            guard let parent else { break }
            url = parent
        }
        return result.reversed()
    }

    var body: some View {
        Group {
            if compact {
                menu(parts[...])
            } else {
                ViewThatFits(in: .horizontal) {
                    row(parts[...]).fixedSize(horizontal: true, vertical: false)
                    row(parts.suffix(max(3, Int(width / 110) - 1)))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 9)
                .frame(height: 27)
                .background(.bar)
            }
        }
        .onAppear { parts = Self.path(to: folder, depth: depth) }
        .onChange(of: depth) { parts = Self.path(to: folder, depth: $0) }
    }

    private func row(_ visible: ArraySlice<Part>) -> some View {
        HStack(spacing: 2) {
            let showVolume = visible.startIndex > 0 && (width >= 440 || visible.startIndex == 1)
            if showVolume, let volume = parts.first {
                segment(volume)
            }
            let hidden = parts.prefix(visible.startIndex).dropFirst(showVolume ? 1 : 0)
            if !hidden.isEmpty {
                if showVolume { separator }
                menu(hidden)
            }
            ForEach(visible) { part in
                if part.id != parts.first?.id { separator }
                segment(part)
            }
        }
        .font(.caption)
    }

    private var separator: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }

    private func segment(_ part: Part) -> some View {
        Group {
            if part.id == depth {
                label(part).fontWeight(.medium).accessibilityAddTraits(.isSelected)
            } else {
                Button { open(part) } label: { label(part) }
                    .buttonStyle(.plain)
                    .foregroundStyle(hovered == part.id ? .primary : .secondary)
                    .background(hovered == part.id ? Color.secondary.opacity(0.15) : .clear,
                                in: RoundedRectangle(cornerRadius: 4))
                    .onHover { hovered = $0 ? part.id : nil }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: part.name))
        .accessibilityIdentifier("desktop.path.\(part.id)")
        .help(part.url.path)
    }

    private func label(_ part: Part) -> some View {
        HStack(spacing: 4) {
            Image(nsImage: part.icon).resizable().frame(width: 15, height: 15).accessibilityHidden(true)
            Text(verbatim: part.name).lineLimit(1).truncationMode(.middle)
        }
        .padding(.horizontal, 3)
        .frame(minHeight: 23)
        .contentShape(Rectangle())
    }

    private func menu(_ hidden: ArraySlice<Part>) -> some View {
        Menu {
            ForEach(hidden) { part in
                Button(part.name) { open(part) }
                    .disabled(part.id == depth)
                    .accessibilityIdentifier("desktop.path.\(part.id)")
            }
        } label: {
            Image(systemName: compact ? "folder" : "ellipsis").frame(width: 22, height: 22)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Folder Path")
        .accessibilityLabel("Folder Path")
        .accessibilityIdentifier("desktop.path.more")
    }

    private func open(_ part: Part) {
        navigate(part.id < 0 ? .enclosing(part.url) : .ancestor(part.id))
    }
}
