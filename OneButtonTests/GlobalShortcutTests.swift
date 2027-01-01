import AppKit
import Carbon.HIToolbox
import XCTest
@testable import OneButton

@MainActor
final class GlobalShortcutTests: XCTestCase {
    func testOnlySupportedCombinationsCanBecomeGlobal() throws {
        XCTAssertNil(ShortcutKey(code: 3, flags: []))
        XCTAssertNil(ShortcutKey(code: 3, flags: [.command, .capsLock]))
        XCTAssertNil(ShortcutKey(code: 53, flags: [.command, .shift]))
        XCTAssertNil(ShortcutKey(code: 3, flags: [.function, .option, .control]))
        let key = try XCTUnwrap(ShortcutKey(code: 3, flags: [.option, .command, .capsLock]))
        XCTAssertEqual(key.label, "⌥⌘F")
        XCTAssertEqual(key.carbonFlags, UInt32(optionKey | cmdKey))
        let space = try XCTUnwrap(ShortcutKey(code: 49, flags: [.control, .shift]))
        XCTAssertEqual(space.carbonFlags, UInt32(controlKey | shiftKey))
        let shortcut = GlobalShortcut()
        let sidebar = try XCTUnwrap(ShortcutKey(code: 1, flags: [.command, .control]))
        let copyPath = try XCTUnwrap(ShortcutKey(code: 8, flags: [.command, .option]))
        XCTAssertFalse(shortcut.save(sidebar))
        XCTAssertFalse(shortcut.save(copyPath))
        XCTAssertFalse(shortcut.save(try XCTUnwrap(ShortcutKey(code: 45, flags: [.command, .shift]))))
        XCTAssertNil(shortcut.current)
    }

    func testSavingReplacingAndClearingSurviveRelaunchWithoutRegisteringByDefault() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var installed: [ShortcutKey] = []
        var pressed: (() -> Void)?
        var toggles = 0
        let shortcut = GlobalShortcut { key, action in
            installed.append(key)
            pressed = action
            return { installed.removeAll { $0 == key } }
        }
        func launch() {
            shortcut.start(defaults: defaults, onConflict: { XCTFail($0) }, toggle: { toggles += 1 })
        }
        launch()
        XCTAssertTrue(installed.isEmpty)
        let first = try XCTUnwrap(ShortcutKey(code: 3, flags: [.command, .shift]))
        let second = try XCTUnwrap(ShortcutKey(code: 49, flags: [.control, .option]))
        XCTAssertTrue(shortcut.save(first))
        XCTAssertTrue(shortcut.save(first))
        XCTAssertEqual(installed, [first])
        pressed?()
        XCTAssertEqual(toggles, 1)
        XCTAssertTrue(shortcut.save(second))
        XCTAssertEqual(installed, [second])
        shortcut.stop()
        XCTAssertTrue(installed.isEmpty)
        launch()
        XCTAssertEqual(installed, [second])
        XCTAssertTrue(shortcut.save(nil))
        launch()
        XCTAssertTrue(installed.isEmpty)
        XCTAssertNil(shortcut.current)
    }

    func testDamagedPreferenceCannotActivateAShortcut() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let shortcut = GlobalShortcut { _, _ in
            XCTFail("Invalid preferences must not reach the system")
            return nil
        }
        let flags: NSEvent.ModifierFlags = [.command, .option]
        for pair in [[3], [3, 0], [3, Int(flags.rawValue) + 1], [65539, Int(flags.rawValue)]] {
            defaults.set(pair, forKey: "globalShortcut")
            shortcut.start(defaults: defaults, onConflict: { XCTFail($0) }, toggle: {})
            XCTAssertNil(shortcut.current)
        }
    }

    func testConflictDoesNotReplaceSavedShortcutAndStartupConflictCanBeCleared() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let original = try XCTUnwrap(ShortcutKey(code: 3, flags: [.command, .option]))
        let other = try XCTUnwrap(ShortcutKey(code: 4, flags: [.command, .option]))
        var removals = 0
        var errors: [String] = []
        var available = true
        let shortcut = GlobalShortcut { key, _ in
            guard available, key == original else { return nil }
            return { removals += 1 }
        }
        func launch() {
            shortcut.start(defaults: defaults, onConflict: { errors.append($0) }, toggle: {})
        }
        launch()
        XCTAssertTrue(shortcut.save(original))
        XCTAssertFalse(shortcut.save(other))
        XCTAssertEqual(shortcut.current, original)
        XCTAssertEqual(removals, 0)
        available = false
        launch()
        XCTAssertEqual(removals, 1)
        XCTAssertEqual(errors.count, 1)
        XCTAssertEqual(shortcut.current, original)
        XCTAssertTrue(shortcut.save(nil))
        launch()
        XCTAssertNil(shortcut.current)
        XCTAssertEqual(errors.count, 1)
    }
}
