import AppKit
import SwiftUI

@MainActor
final class FileSharing: NSObject, @MainActor NSSharingServicePickerDelegate, NSSharingServiceDelegate {
    private var picker: NSSharingServicePicker?
    var onError: ((String) -> Void)?

    private func prepare(_ urls: [URL]) -> NSSharingServicePicker? {
        guard !urls.isEmpty else { return nil }
        picker?.close()
        let current = NSSharingServicePicker(items: urls)
        current.delegate = self
        picker = current
        return current
    }

    func present(_ urls: [URL], from sender: NSView) {
        guard sender.window != nil else { return }
        prepare(urls)?.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
    }

    func menuItem(for urls: [URL], excludingPhotos: Bool) -> NSMenuItem? {
        let item = prepare(urls)?.standardShareMenuItem
        if excludingPhotos {
            item?.title = urls.count == 1
                ? String(localized: "Share Only 1 File…")
                : String(localized: "Share Only \(urls.count) Files…")
        }
        return item
    }

    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker,
                              didChoose service: NSSharingService?) {
        if picker === sharingServicePicker { picker = nil }
    }

    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker,
                              delegateFor sharingService: NSSharingService) -> NSSharingServiceDelegate? {
        self
    }

    func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        if (error as NSError).code != NSUserCancelledError { onError?(error.localizedDescription) }
    }
}

// AppKit expects NSSharingServicePicker to be presented on mouse-down with a real view anchor.
struct SystemShareButton: NSViewRepresentable {
    let enabled: Bool
    let attachmentCount: Int?
    let present: (NSView) -> Void

    func makeNSView(context: Context) -> ShareButton {
        let button = ShareButton()
        button.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: nil)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.setAccessibilityIdentifier("desktop.share")
        button.target = button
        button.action = #selector(ShareButton.share)
        button.sendAction(on: .leftMouseDown)
        return button
    }

    func updateNSView(_ button: ShareButton, context: Context) {
        let label: String
        if let attachmentCount {
            label = attachmentCount == 1
                ? String(localized: "Share 1 Attachment…")
                : String(localized: "Share All \(attachmentCount) Attachments…")
        } else {
            label = String(localized: "Share…")
        }
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.isEnabled = enabled
        button.present = present
    }

    final class ShareButton: NSButton {
        var present: ((NSView) -> Void)?
        @objc func share() { present?(self) }
    }
}
