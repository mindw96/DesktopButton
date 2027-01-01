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

        router.install { filter, _ in received.append(filter) }
        router.install { filter, _ in received.append(filter) }
        XCTAssertEqual(received, [FolderFilter(kind: .images, modifiedToday: true)])
    }

    func testWarmLaunchReopensEvenForSameFilterAndPlainActionClearsFilters() {
        let router = FolderShortcutRouter()
        var received: [FolderFilter] = []
        router.install { filter, _ in received.append(filter) }
        XCTAssertTrue(received.isEmpty)

        router.request(ShowPDFsIntent.filter)
        router.request(ShowPDFsIntent.filter)
        router.request(ShowConnectedFolderIntent.filter)
        XCTAssertEqual(received, [FolderFilter(kind: .pdf), FolderFilter(kind: .pdf), FolderFilter()])
    }

    func testShortcutsShowTheAppOnTheAuthenticatedMac() {
        XCTAssertEqual(FolderShortcuts.appShortcuts.count, 5)
        checkPresentation(ShowConnectedFolderIntent.self)
        checkPresentation(ShowImagesModifiedTodayIntent.self)
        checkPresentation(ShowPDFsIntent.self)
        checkPresentation(ShowFavoriteIntent.self)
        checkPresentation(ShowRecentlyAddedIntent.self)
    }

    func testColdFavoriteRouteCarriesIdentityButDoesNotAffectOtherActions() {
        let router = FolderShortcutRouter()
        router.request(FolderFilter(), favoriteID: "root-42")
        var ids: [String?] = []
        router.install { _, id in ids.append(id) }
        router.request(ShowRecentlyAddedIntent.filter)
        XCTAssertEqual(ids, ["root-42", nil])
        XCTAssertEqual(ShowRecentlyAddedIntent.filter.date, .recentlyAdded)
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
