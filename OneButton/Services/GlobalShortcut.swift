import Carbon.HIToolbox
import SwiftUI

struct ShortcutKey: Equatable {
    let code: UInt16
    let modifiers: NSEvent.ModifierFlags
    let label: String

    // Carbon registers physical keys. Keep the label stable when switching input sources.
    private static let keys: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2",
        20: "3", 21: "4", 22: "6", 23: "5", 25: "9", 26: "7", 28: "8", 29: "0", 31: "O",
        32: "U", 34: "I", 35: "P", 37: "L", 38: "J", 40: "K", 45: "N", 46: "M", 49: "␣"
    ]

    init?(code: UInt16, flags: NSEvent.ModifierFlags) {
        let allowed: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
        let modifiers = flags.intersection(allowed)
        guard modifiers.rawValue.nonzeroBitCount >= 2, !flags.contains(.function),
              let key = Self.keys[code] else { return nil }
        self.code = code
        self.modifiers = modifiers
        label = (modifiers.contains(.control) ? "⌃" : "") + (modifiers.contains(.option) ? "⌥" : "")
            + (modifiers.contains(.shift) ? "⇧" : "") + (modifiers.contains(.command) ? "⌘" : "") + key
    }

    var carbonFlags: UInt32 {
        var value = 0
        if modifiers.contains(.control) { value |= controlKey }
        if modifiers.contains(.option) { value |= optionKey }
        if modifiers.contains(.shift) { value |= shiftKey }
        if modifiers.contains(.command) { value |= cmdKey }
        return UInt32(value)
    }

    var reservedByApp: Bool {
        (code == kVK_ANSI_S && modifiers == [.command, .control])
            || (code == kVK_ANSI_N && modifiers == [.command, .shift])
            || (code == kVK_ANSI_C && modifiers == [.command, .option])
    }
}

@MainActor
final class GlobalShortcut: NSObject, ObservableObject, NSWindowDelegate {
    typealias Register = @MainActor (ShortcutKey, @escaping () -> Void) -> (() -> Void)?
    private static let preference = "globalShortcut"
    private static let unavailable = String(localized: "This shortcut is unavailable. Try another combination.")
    private let register: Register
    private var unregister: (() -> Void)?
    private var defaults: UserDefaults?
    private var toggle: (() -> Void)?
    private var panel: ShortcutPanel?
    private(set) var current: ShortcutKey?
    @Published private var candidate: ShortcutKey?
    @Published private var conflict = false
    var willPresent: (() -> Void)?
    var didDismiss: (() -> Void)?

    init(register: @escaping Register = { key, action in
        guard let binding = HotKey(key, action: action) else { return nil }
        return { binding.remove() }
    }) {
        self.register = register
    }

    func start(defaults: UserDefaults, onConflict: (String) -> Void, toggle: @escaping () -> Void) {
        stop()
        self.defaults = defaults
        self.toggle = toggle
        guard let pair = defaults.array(forKey: Self.preference) as? [UInt], pair.count == 2,
              let code = UInt16(exactly: pair[0]),
              let key = ShortcutKey(code: code, flags: .init(rawValue: pair[1])),
              key.modifiers.rawValue == pair[1] else { return }
        current = key
        unregister = key.reservedByApp ? nil : register(key, toggle)
        if unregister == nil { onConflict(Self.unavailable) }
    }

    func stop() {
        unregister?()
        unregister = nil
        current = nil
        toggle = nil
        defaults = nil
    }

    func save(_ key: ShortcutKey?) -> Bool {
        guard key?.reservedByApp != true else { return false }
        if current == key, unregister != nil { return true }
        var replacement: (() -> Void)?
        // Keep the working shortcut if macOS rejects the new combination.
        if let key, let toggle {
            replacement = register(key, toggle)
            guard replacement != nil else { return false }
        }
        unregister?()
        unregister = replacement
        current = key
        defaults?.set(key.map { [UInt($0.code), $0.modifiers.rawValue] }, forKey: Self.preference)
        return true
    }

    func bringForward() -> Bool {
        guard let panel else { return false }
        panel.makeKeyAndOrderFront(nil)
        return true
    }

    func present() {
        guard !bringForward() else { return }
        candidate = current
        conflict = current != nil && toggle != nil && unregister == nil
        let panel = ShortcutPanel(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = String(localized: "Keyboard Shortcut")
        panel.setAccessibilityIdentifier("desktop.shortcut.panel")
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.delegate = self
        panel.capture = { [weak self] key in
            self?.candidate = key
            self?.conflict = key.reservedByApp
        }
        let host = NSHostingController(rootView: Recorder(shortcut: self))
        panel.contentViewController = host
        panel.setContentSize(host.view.fittingSize)
        self.panel = panel
        willPresent?()
        NSApp.activate(ignoringOtherApps: true)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let panel, notification.object as? NSWindow === panel else { return }
        self.panel = nil
        DispatchQueue.main.async { [weak self] in self?.didDismiss?() }
    }

    private struct Recorder: View {
        @ObservedObject var shortcut: GlobalShortcut

        var body: some View {
            VStack(spacing: 14) {
                Text("Press a letter, number, or Space with at least two of ⌃, ⌥, ⇧, and ⌘.")
                    .multilineTextAlignment(.center)
                Text(verbatim: shortcut.candidate?.label ?? String(localized: "Not Set"))
                    .font(.title2.weight(.medium))
                if shortcut.conflict {
                    Text(verbatim: GlobalShortcut.unavailable).foregroundStyle(.red)
                }
                HStack {
                    Button("Clear Shortcut") {
                        if shortcut.save(nil) { shortcut.panel?.close() }
                    }.disabled(shortcut.current == nil)
                    Spacer()
                    Button("Cancel") { shortcut.panel?.close() }.keyboardShortcut(.cancelAction)
                    Button("Save") {
                        if shortcut.save(shortcut.candidate) { shortcut.panel?.close() }
                        else { shortcut.conflict = true }
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(shortcut.candidate == nil || shortcut.candidate?.reservedByApp == true)
                }
            }
            .frame(width: 330)
            .padding(20)
        }
    }
}

private final class ShortcutPanel: NSPanel {
    var capture: ((ShortcutKey) -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard let key = ShortcutKey(code: event.keyCode, flags: event.modifierFlags) else {
            return super.performKeyEquivalent(with: event)
        }
        capture?(key)
        return true
    }

    override func keyDown(with event: NSEvent) {
        if let key = ShortcutKey(code: event.keyCode, flags: event.modifierFlags) { capture?(key) }
        else { super.keyDown(with: event) }
    }
}

@MainActor
private final class HotKey {
    private let id: EventHotKeyID
    private let action: () -> Void
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init?(_ shortcut: ShortcutKey, action: @escaping () -> Void) {
        self.action = action
        id = EventHotKeyID(signature: 0x46494252, id: shortcut.carbonFlags << 8 | UInt32(shortcut.code))
        let target = GetApplicationEventTarget()
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        guard RegisterEventHotKey(UInt32(shortcut.code), shortcut.carbonFlags, id, target,
                                  OptionBits(kEventHotKeyExclusive), &key) == noErr else { return nil }
        let status = InstallEventHandler(target, { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            return MainActor.assumeIsolated {
                let binding = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
                var pressed = EventHotKeyID()
                guard GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                        EventParamType(typeEventHotKeyID), nil,
                                        MemoryLayout<EventHotKeyID>.size, nil, &pressed) == noErr,
                      pressed.signature == binding.id.signature, pressed.id == binding.id.id else {
                    return OSStatus(eventNotHandledErr)
                }
                binding.action()
                return noErr
            }
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        if status != noErr { remove(); return nil }
    }

    func remove() {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
        key = nil
        handler = nil
    }

    isolated deinit { remove() }
}
