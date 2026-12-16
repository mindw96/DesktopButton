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

    func menuItem(for urls: [URL]) -> NSMenuItem? {
        prepare(urls)?.standardShareMenuItem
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
    let present: (NSView) -> Void

    func makeNSView(context: Context) -> ShareButton {
        let label = String(localized: "Share…")
        let button = ShareButton()
        button.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: label)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.setAccessibilityIdentifier("desktop.share")
        button.target = button
        button.action = #selector(ShareButton.share)
        button.sendAction(on: .leftMouseDown)
        return button
    }

    func updateNSView(_ button: ShareButton, context: Context) {
        button.isEnabled = enabled
        button.present = present
    }

    final class ShareButton: NSButton {
        var present: ((NSView) -> Void)?
        @objc func share() { present?(self) }
    }
}
