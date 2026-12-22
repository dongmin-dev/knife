import Foundation
import Testing

typealias MenuRecords = [[String: Any]]

func record(for bundle: String, allowed: Bool) -> MenuRecords {
    let key = ["bundle": ["_0": bundle]]
    return [key, ["location": key, "menuItemLocations": [key], "isAllowed": allowed, "extra": Data([0, 3, 1])]]
}

func encodeRecords(_ records: MenuRecords) throws -> Data {
    try PropertyListSerialization.data(fromPropertyList: records, format: .binary, options: 0)
}

func decodeRecords(_ data: Data) throws -> MenuRecords {
    let result = try PropertyListSerialization.propertyList(from: data, format: nil)
    return try #require(result as? MenuRecords)
}

struct MenuBarItemsTests {
    private let unrelated = record(for: "example.other", allowed: false)
    private let target = record(for: MenuBarItems.agent, allowed: true)

    @Test func togglingAnExistingItemPreservesOtherRecordsAndUnknownFields() throws {
        let more = record(for: "example.visible", allowed: true)
        var expected = unrelated + target + more
        let items = try MenuBarItems(encodeRecords(expected))
        let hidden = try decodeRecords(items.settingVisibility(.hidden))
        expected[3]["isAllowed"] = false
        #expect(hidden as NSArray == expected as NSArray)
    }

    @Test func restoringTheSystemDefaultRemovesOnlyTheNewPair() throws {
        let items = try MenuBarItems(encodeRecords(unrelated))
        #expect(items.visibility == .inherited)
        let hidden = try MenuBarItems(items.settingVisibility(.hidden))
        #expect(hidden.visibility == .hidden)
        let original = try decodeRecords(hidden.settingVisibility(.inherited))
        #expect(original as NSArray == unrelated as NSArray)
    }

    @Test func refusesMalformedOrAmbiguousRecords() throws {
        let key = MenuBarItems.location
        let ambiguous = ["bundle": ["_0": MenuBarItems.agent, "_1": "unknown"]]
        let malformed: [MenuRecords] = [
            [], [key], target + target, [key, unrelated[1]], [key, [:]],
            [[:], ["location": [:], "isAllowed": true]],
            [ambiguous, ["location": ambiguous, "isAllowed": true]],
            [key, ["location": key, "isAllowed": "true"]],
            [key, ["location": key, "isAllowed": 1]],
            [key, ["location": key, "isAllowed": 0]],
        ]
        for records in malformed {
            let data = try encodeRecords(records)
            #expect(throws: IconError.format) { try MenuBarItems(data) }
        }
        #expect(throws: IconError.format) { try MenuBarItems(Data([0, 1, 2])) }
    }

    @Test func refusesToSaveAnEmptyMenu() throws {
        let onlyItem = try MenuBarItems(encodeRecords(target))
        #expect(throws: IconError.format) { try onlyItem.settingVisibility(.inherited) }
    }

    @Test func distinguishesMissingValuesFromExplicitChoices() throws {
        #expect(try Visibility(nil) == .inherited)
        #expect(try Visibility(true) == .visible)
        #expect(try Visibility(false) == .hidden)
        #expect(throws: IconError.format) { try Visibility(NSNumber(value: 1)) }
    }
}

struct AccessAndProcessTests {
    @Test func aMissingResponseRefreshesTheMenuBarOnlyOnceUntilDeliveryRecovers() {
        var recovery = MenuBarRecovery()
        #expect(recovery.action(for: .received) == .none)
        #expect(recovery.action(for: .missed) == .reload)
        #expect(recovery.action(for: .missed) == .reportFailure)
        #expect(recovery.action(for: .missed) == .reportFailure)
        #expect(recovery.action(for: .received) == .none)
        #expect(recovery.action(for: .missed) == .reload)
    }

    @Test func unavailableDiagnosticsNeverCauseOrRearmAReload() {
        var recovery = MenuBarRecovery()
        #expect(recovery.action(for: .unavailable) == .none)
        #expect(recovery.action(for: .missed) == .reload)
        #expect(recovery.action(for: .unavailable) == .none)
        #expect(recovery.action(for: .missed) == .reportFailure)
    }

    @Test func onlyAcceptsTheControlCenterPreferencesFolder() throws {
        let expected = ControlCenterAccess.folder
        #expect(ControlCenterAccess.accepts(expected))
        #expect(!ControlCenterAccess.accepts(expected.deletingLastPathComponent()))
        #expect(!ControlCenterAccess.accepts(expected.appending(path: "Extra")))
        #expect(!ControlCenterAccess.accepts(URL.homeDirectory.appending(path: "Library/Preferences")))
        let remote = try #require(URL(string: "https://example.com"))
        #expect(!ControlCenterAccess.accepts(remote.appending(path: expected.path)))
        let link = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: expected)
        defer { try? FileManager.default.removeItem(at: link) }
        #expect(!ControlCenterAccess.accepts(link))
    }

    @Test func rejectsMissingBookmarksAndWrongFoldersWithoutSavingAccess() throws {
        let storage = try TestDefaults()
        let access = ControlCenterAccess(defaults: storage.store)
        #expect(throws: IconError.access) { try access.open() }
        #expect(throws: IconError.folder) { try access.remember(URL.homeDirectory) }
        #expect(storage.store.data(forKey: "controlCenterBookmark") == nil)
    }

    @Test func ignoresTransientAgentOmissionsAndDetectsRestarts() {
        var history = AgentHistory()
        let snapshots: [(Set<pid_t>, Bool)] = [
            ([41, 42], true), ([42], false), ([], false), ([41, 42, -1, 0], false),
            ([41, 43], true), ([43], false), ([44, 43], true),
        ]
        for (processes, restarted) in snapshots {
            let detected = history.containsNewProcess(processes)
            #expect(detected == restarted)
        }
    }
}
