import AppKit
import XCTest
@testable import OneButton

@MainActor
final class PopoverSizeTests: XCTestCase {
    func testEscapeDuringGripDragDiscardsFurtherMotionAndMouseUp() throws {
        let suite = "OneButton.SizeTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = PopoverSize(defaults: defaults)
        let grip = ResizeGrip.Grip(frame: NSRect(x: 0, y: 0, width: 22, height: 22))
        let window = NSWindow(contentRect: grip.frame, styleMask: .borderless, backing: .buffered, defer: true)
        window.contentView = grip
        grip.model = model
        let down = try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseDown, location: .zero,
                                                modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                                                modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                                characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                                isARepeat: false, keyCode: 53))
        let dragged = try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseDragged, location: .zero,
                                                   modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                                   context: nil, eventNumber: 2, clickCount: 1, pressure: 1))
        NSApp.postEvent(escape, atStart: true)
        NSApp.postEvent(dragged, atStart: true)
        grip.mouseDown(with: down)
        model.drag(to: CGPoint(x: 500, y: 500))
        XCTAssertFalse(model.finishDrag(commit: true))
        XCTAssertEqual(model.size, PopoverSize.defaultSize)
        XCTAssertNil(defaults.object(forKey: "popoverWidth"))
    }

    func testSizePersistsAndRestoresInTheProvidedDefaults() {
        let suite = "OneButton.SizeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let size = PopoverSize(defaults: defaults)
        XCTAssertEqual(size.size, CGSize(width: 340, height: 440))
        size.resize(to: CGSize(width: 500, height: 540))
        size.save()
        XCTAssertEqual(PopoverSize(defaults: defaults).size, CGSize(width: 500, height: 540))
    }

    func testMovingBetweenScreensRestoresPreferredDimensions() {
        let suite = "OneButton.SizeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let popover = PopoverSize(defaults: defaults)
        let large = CGSize(width: 1200, height: 1040)
        let small = CGSize(width: 800, height: 620)
        let preferred = CGSize(width: 900, height: 850)
        popover.resize(to: preferred)
        popover.save()

        popover.fit(in: small, fromLeadingEdge: false)
        XCTAssertEqual(popover.size, small)
        popover.fit(in: large, fromLeadingEdge: true)
        XCTAssertEqual(popover.size, preferred)

        popover.fit(in: small, fromLeadingEdge: false)
        popover.resize(to: CGSize(width: 700, height: small.height))
        popover.save()
        popover.fit(in: large, fromLeadingEdge: true)
        let resized = CGSize(width: 700, height: preferred.height)
        XCTAssertEqual(popover.size, resized)
        XCTAssertEqual(PopoverSize(defaults: defaults).size, resized)
    }

    func testReturningToFittedWidthDuringADragPreservesPreferredWidth() {
        let suite = "OneButton.SizeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let popover = PopoverSize(defaults: defaults)
        let preferred = CGSize(width: 900, height: 850)
        let small = CGSize(width: 800, height: 620)
        popover.resize(to: preferred)
        popover.save()
        popover.fit(in: small, fromLeadingEdge: false)
        popover.resize(to: CGSize(width: 799, height: 620))
        popover.resize(to: small)
        popover.save()
        popover.fit(in: PopoverSize.maximumSize, fromLeadingEdge: true)
        XCTAssertEqual(popover.size, preferred)
        XCTAssertEqual(PopoverSize(defaults: defaults).size, preferred)

        popover.fit(in: small, fromLeadingEdge: false)
        popover.resize(to: CGSize(width: 750, height: 570))
        popover.resize(to: CGSize(width: 800, height: 510))
        popover.save()
        XCTAssertEqual(PopoverSize(defaults: defaults).size, CGSize(width: 900, height: 510))
    }

    func testCancelledResizeRestoresFittedSizeAndLeavesPreferencesIntact() {
        let suite = "OneButton.SizeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let popover = PopoverSize(defaults: defaults)
        let preferred = CGSize(width: 900, height: 850)
        let small = CGSize(width: 800, height: 620)
        popover.resize(to: preferred)
        popover.save()
        popover.fit(in: small, fromLeadingEdge: true)
        let preview = CGSize(width: 520, height: 450)
        popover.beginDrag(at: .zero)
        popover.drag(to: CGPoint(x: 280, y: 170))
        XCTAssertEqual(popover.size, preview)
        XCTAssertEqual(PopoverSize(defaults: defaults).size, preferred)
        XCTAssertTrue(popover.finishDrag(commit: false))
        popover.drag(to: CGPoint(x: 300, y: 180))
        XCTAssertFalse(popover.finishDrag(commit: true))
        XCTAssertEqual(popover.size, small)
        popover.fit(in: PopoverSize.maximumSize, fromLeadingEdge: false)
        XCTAssertEqual(popover.size, preferred)
        XCTAssertEqual(PopoverSize(defaults: defaults).size, preferred)
    }

    func testMinimumMaximumAndScreenBounds() {
        let screen = CGSize(width: 800, height: 600)
        XCTAssertEqual(PopoverSize.clamped(CGSize(width: 100, height: 100), available: screen),
                       CGSize(width: 300, height: 260))
        XCTAssertEqual(PopoverSize.clamped(CGSize(width: 1800, height: 1800), available: screen), screen)
        XCTAssertEqual(PopoverSize.clamped(CGSize(width: 1800, height: 1800),
                                          available: CGSize(width: 2200, height: 2200)),
                       CGSize(width: 960, height: 900))
        XCTAssertEqual(PopoverSize.clamped(CGSize(width: 500, height: 500),
                                          available: CGSize(width: 200, height: 180)),
                       CGSize(width: 200, height: 180))
    }

    func testInvalidSavedDimensionsUseFiniteDefaults() {
        XCTAssertEqual(PopoverSize.clamped(CGSize(width: CGFloat.nan, height: CGFloat.infinity),
                                          available: PopoverSize.maximumSize), PopoverSize.defaultSize)
    }

    func testScreenCoordinateDragSupportsBothCorners() {
        let size = CGSize(width: 340, height: 440)
        let start = CGPoint(x: 500, y: 500)
        XCTAssertEqual(PopoverSize.draggedSize(from: size, start: start, current: CGPoint(x: 340, y: 400),
                                              fromLeadingEdge: true), CGSize(width: 500, height: 540))
        XCTAssertEqual(PopoverSize.draggedSize(from: size, start: start, current: CGPoint(x: 660, y: 400),
                                              fromLeadingEdge: false), CGSize(width: 500, height: 540))
        XCTAssertEqual(PopoverSize.draggedSize(from: size, start: start, current: CGPoint(x: 560, y: 560),
                                              fromLeadingEdge: true), CGSize(width: 280, height: 380))
    }
}
