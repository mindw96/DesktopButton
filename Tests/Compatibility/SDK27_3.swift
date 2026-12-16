// Compile only. This file is outside all app and test targets.
// See docs/OS-27.3.md for the SDKs, deployment targets, and run commands.
import PhotosUI
import SwiftUI

private struct Attachment: Identifiable, Transferable {
    let id: UUID
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (item: Self) in item.url })
    }
}

private struct AttachmentPickerProbe: View {
    enum Filter { case all, screenshots, portrait, landscape }

    @State private var picks = [PhotosPickerItem]()
    @Namespace private var namespace
    let sample: Attachment
    let filter: Filter

    var body: some View {
        if #available(macOS 27.3, iOS 27.3, *) {
            PhotosPicker(selection: $picks, selectionRange: 1..., selectionBehavior: .ordered,
                         matching: matchingFilter) {
                Text("Add from Photos")
            }
            Text("Drag").draggable(sample, containerNamespace: namespace)
        } else {
            PhotosPicker(selection: $picks, maxSelectionCount: nil, selectionBehavior: .ordered,
                         matching: .images) {
                Text("Add from Photos")
            }
        }
    }

    @available(macOS 27.3, iOS 27.3, *)
    private var matchingFilter: PHPickerFilter {
        switch filter {
        case .all: .images
        case .screenshots: .screenshots
        case .portrait: .all(of: [.images, .portraitAspectRatio])
        case .landscape: .all(of: [.images, .landscapeAspectRatio])
        }
    }

    @available(macOS 27.3, iOS 27.3, *)
    func requestPreview(_ item: PhotosPickerItem, completion: @escaping (Result<Data, Error>) -> Void) {
        item.requestThumbnailImageURL(preferredSize: .small) { result in
            // The system can remove the temporary URL as soon as this callback returns.
            completion(result.flatMap { url in Result { try Data(contentsOf: url) } })
        }
    }
}

#if os(macOS)
import AppKit

@MainActor
private func presentSharePicker(_ urls: [URL], from view: NSView) {
    guard !urls.isEmpty else { return }
    let picker = NSSharingServicePicker(items: urls)
    picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
}
#endif
