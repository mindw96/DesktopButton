import AppKit
import SwiftUI
import XCTest
@testable import OneButton

@MainActor
final class RenameFieldTests: XCTestCase {
    func testSelectionUsesUTF16AndLeavesOnlyTheLastExtension() {
        for (name, expected) in [
            ("👩‍💻 실험 결과.png", "👩‍💻 실험 결과"),
            ("한글.자료.tar.gz", "한글.자료.tar"),
            (".env.local", ".env"),
            (".env", ".env"),
            ("README", "README"),
            ("file.", "file."),
            ("", "")
        ] {
            let range = RenameField.initialSelection(name, isDirectory: false)
            XCTAssertEqual((name as NSString).substring(with: range), expected)
            XCTAssertEqual(RenameField.initialSelection(name, isDirectory: true),
                           NSRange(location: 0, length: name.utf16.count))
        }
    }

    func testEditorUpdatesNameAndRoutesOnlySubmitAndCancel() {
        var value = "old.txt"
        var actions: [String] = []
        let field = RenameField(name: Binding(get: { value }, set: { value = $0 }), isDirectory: false,
                                cancel: { actions.append("cancel") }, submit: { actions.append(value) })
        let delegate = field.makeCoordinator()
        let input = NSTextField(string: "수정.txt")
        let editor = NSTextView()
        delegate.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: input))
        XCTAssertFalse(delegate.control(input, textView: editor, doCommandBy: #selector(NSResponder.moveLeft(_:))))
        XCTAssertTrue(delegate.control(input, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        XCTAssertTrue(delegate.control(input, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        XCTAssertEqual(actions, ["수정.txt", "cancel"])
    }
}
