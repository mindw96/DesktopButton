import AppIntents
import XCTest
@testable import OneButton

@MainActor
final class FolderShortcutsTests: XCTestCase {
    func testColdLaunchDeliversOnlyLatestRequestOnce() {
        let router = FolderShortcutRouter()
        var received: [FolderFilter] = []
        router.request(ShowPDFsIntent.filter)
        router.request(ShowImagesModifiedTodayIntent.filter)

        router.install { received.append($0) }
        router.install { received.append($0) }
        XCTAssertEqual(received, [FolderFilter(kind: .images, modifiedToday: true)])
    }

    func testWarmLaunchReopensEvenForSameFilterAndPlainActionClearsFilters() {
        let router = FolderShortcutRouter()
        var received: [FolderFilter] = []
        router.install { received.append($0) }
        XCTAssertTrue(received.isEmpty)

        router.request(ShowPDFsIntent.filter)
        router.request(ShowPDFsIntent.filter)
        router.request(ShowConnectedFolderIntent.filter)
        XCTAssertEqual(received, [FolderFilter(kind: .pdf), FolderFilter(kind: .pdf), FolderFilter()])
    }

    func testShortcutsShowTheAppOnTheAuthenticatedMac() {
        XCTAssertEqual(FolderShortcuts.appShortcuts.count, 3)
        checkPresentation(ShowConnectedFolderIntent.self)
        checkPresentation(ShowImagesModifiedTodayIntent.self)
        checkPresentation(ShowPDFsIntent.self)
    }

    private func checkPresentation<Action: AppIntent>(_ action: Action.Type) {
        XCTAssertEqual(action.authenticationPolicy, .requiresLocalDeviceAuthentication)
        if #available(macOS 26, *) {
            XCTAssertEqual(action.supportedModes, .foreground(.immediate))
        } else {
            XCTAssertTrue(action.openAppWhenRun)
        }
    }
}
