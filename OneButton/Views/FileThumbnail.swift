import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct CloudDownloadBadge: View {
    var body: some View {
        Image(systemName: "icloud.and.arrow.down")
            .font(.caption2.weight(.semibold))
            .padding(2)
            .background(.regularMaterial, in: Capsule())
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct FileThumbnail<Fallback: View>: View {
    let item: DesktopItem
    let size: CGFloat
    let revision: Int
    @ViewBuilder let fallback: () -> Fallback
    @Environment(\.displayScale) private var scale
    @State private var loaded: (key: FileSelectionKey, image: CGImage)?

    var body: some View {
        let key = item.isDirectory || item.isDownloadPending ? nil : item.selectionKey
        return Group {
            if let loaded, loaded.key == key {
                Image(decorative: loaded.image, scale: scale).resizable().scaledToFit()
            } else {
                fallback()
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .task(id: Request(key: key, pixels: size * scale, revision: revision), priority: .utility) {
            guard let key else { loaded = nil; return }
            let result = await ThumbnailLoader.image(for: key, pixels: size * scale)
            if !Task.isCancelled { loaded = result.map { (key, $0) } }
        }
    }

    private struct Request: Equatable {
        let key: FileSelectionKey?
        let pixels: CGFloat
        let revision: Int
    }
}

enum ThumbnailLoader {
    private static let documents: Set<String> = [
        "pages", "numbers", "key", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "odt", "ods", "odp", "rtf"
    ]

    @MainActor private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 192
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    @concurrent
    static func cacheKey(for key: FileSelectionKey, pixels: CGFloat) async -> String? {
        guard !Task.isCancelled, key.url.isFileURL else { return nil }
        let ext = key.url.pathExtension.lowercased()
        if !documents.contains(ext) {
            guard let type = UTType(filenameExtension: ext),
                  type.conforms(to: .image) || type.conforms(to: .pdf) ||
                  type.conforms(to: .movie) || type.conforms(to: .video)
            else { return nil }
        }
        // Never hydrate File Provider placeholders or follow links during passive browsing.
        var info = stat()
        guard lstat(key.url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_size > 0, info.st_flags & UInt32(SF_DATALESS) == 0,
              FileIdentity(info) == key.identity, FileManager.default.isReadableFile(atPath: key.url.path) else { return nil }
        let modified = info.st_mtimespec
        return "\(key.url.absoluteString):\(info.st_dev):\(info.st_ino):\(info.st_size):\(modified.tv_sec):\(modified.tv_nsec):\(pixels)"
    }

    @MainActor
    static func image(for key: FileSelectionKey, pixels: CGFloat) async -> CGImage? {
        guard let stamp = await cacheKey(for: key, pixels: pixels), !Task.isCancelled else { return nil }
        if let image = cache.object(forKey: stamp as NSString) { return image }
        let request = QLThumbnailGenerator.Request(fileAt: key.url, size: CGSize(width: pixels, height: pixels),
                                                    scale: 1, representationTypes: .thumbnail)
        let result = await withTaskCancellationHandler {
            try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        } onCancel: {
            QLThumbnailGenerator.shared.cancel(request)
        }
        guard let image = result?.cgImage, !Task.isCancelled, await cacheKey(for: key, pixels: pixels) == stamp else { return nil }
        cache.setObject(image, forKey: stamp as NSString, cost: image.bytesPerRow * image.height)
        return image
    }
}
