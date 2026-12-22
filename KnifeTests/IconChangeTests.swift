import Foundation
import Testing

private final class TestMenu {
    let storage: TestDefaults
    let preferences: IconPreferences
    let controlDomain: String
    let hostDomain: String
    let unrelated = record(for: "example.other", allowed: true)

    init() throws {
        storage = try TestDefaults()
        controlDomain = storage.name + ".control"
        hostDomain = storage.name + ".host"
        preferences = IconPreferences(controlCenter: controlDomain, agent: hostDomain)
        try replaceRecords(unrelated)
    }

    deinit {
        CFPreferencesSetValue(
            "trackedApplications" as CFString, nil, controlDomain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(controlDomain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        for scope in [kCFPreferencesCurrentHost, kCFPreferencesAnyHost] {
            CFPreferencesSetValue(
                "NSStatusItem VisibleCC Item-0" as CFString, nil, hostDomain as CFString,
                kCFPreferencesCurrentUser, scope)
            CFPreferencesSynchronize(hostDomain as CFString, kCFPreferencesCurrentUser, scope)
        }
    }

    func change() -> IconChange {
        IconChange(preferences: preferences, defaults: storage.store)
    }

    func setAutosavedVisibility(_ value: Bool?) throws {
        CFPreferencesSetValue(
            "NSStatusItem VisibleCC Item-0" as CFString, value as CFPropertyList?, hostDomain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        try #require(CFPreferencesSynchronize(hostDomain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost))
    }

    var autosavedVisibility: Bool? {
        CFPreferencesCopyValue(
            "NSStatusItem VisibleCC Item-0" as CFString, hostDomain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? Bool
    }

    func replaceRecords(_ records: MenuRecords) throws {
        let data = try encodeRecords(records)
        CFPreferencesSetValue(
            "trackedApplications" as CFString, data as CFData, controlDomain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        try #require(
            CFPreferencesSynchronize(controlDomain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost))
    }

    func records() throws -> MenuRecords {
        let data = CFPreferencesCopyValue(
            "trackedApplications" as CFString, controlDomain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return try decodeRecords(#require(data as? Data))
    }
}

struct IconChangeTests {
    @Test func aManualRequestRefreshesStaleSettingsButFileEventsDoNotRepeatIt() throws {
        let menu = try TestMenu()
        try menu.preferences.set(.hidden)
        let change = menu.change()
        try change.begin(hiding: true)
        #expect(change.isPending)
        #expect(try menu.preferences.read().menuBar == .visible)
        try change.finish()
        try change.begin(hiding: true)
        #expect(!change.isPending)
        #expect(try menu.preferences.read() == .hidden)
        try change.begin(hiding: false)
        #expect(!change.isEnabled)
        #expect(try menu.preferences.read() == .hidden)
    }

    @Test func aDamagedAutosavedValueCannotBeMistakenForALegacyBackup() throws {
        let menu = try TestMenu()
        let initial = try menu.preferences.read()
        let backup = try PropertyListEncoder().encode(["menuBar": "inherited", "host": "visible", "anyHost": "invalid"])
        menu.storage.store.set(backup, forKey: "originalIconVisibility")
        let change = menu.change()
        #expect(throws: IconError.backup) { try change.begin(hiding: false) }
        #expect(try menu.preferences.read() == initial)
        #expect(menu.storage.store.data(forKey: "originalIconVisibility") == backup)
    }

    @Test(arguments: [Visibility.inherited, .visible, .hidden])
    func hidesRecreatedItemsAndRestoresAutosavedVisibility(original: Visibility) throws {
        let menu = try TestMenu()
        try menu.setAutosavedVisibility(original.value)
        let change = menu.change()
        try change.begin(hiding: true)
        try change.finish()
        #expect(menu.autosavedVisibility == false)
        try menu.setAutosavedVisibility(true)
        try change.begin(hiding: true)
        #expect(change.isPending)
        try change.finish()
        #expect(menu.autosavedVisibility == false)
        let relaunched = menu.change()
        try relaunched.begin(hiding: false)
        try relaunched.finish()
        #expect(menu.autosavedVisibility == original.value)
    }

    @Test func preservesTheOriginalSettingsFromVersionOne() throws {
        let menu = try TestMenu()
        let backup = try PropertyListEncoder().encode(["menuBar": "inherited", "host": "visible"])
        menu.storage.store.set(backup, forKey: "originalIconVisibility")
        try menu.preferences.set(.hidden)
        try menu.setAutosavedVisibility(true)
        let upgrade = menu.change()
        try upgrade.begin(hiding: true, refresh: true)
        try upgrade.finish()
        #expect(menu.autosavedVisibility == false)
        let nextLaunch = menu.change()
        try nextLaunch.begin(hiding: false)
        try nextLaunch.finish()
        let restored = try menu.preferences.read()
        #expect(restored.host == .visible)
        #expect(restored.menuBar == .inherited)
        #expect(menu.autosavedVisibility == true)
        #expect(!nextLaunch.isEnabled)
    }

    @Test(arguments: [Visibility.inherited, .visible, .hidden], [Visibility.inherited, .visible, .hidden])
    func restoresEveryOriginalChoiceAcrossLaunches(menuBar: Visibility, host: Visibility) throws {
        let menu = try TestMenu()
        let initial = IconVisibility(menuBar: menuBar, host: host, anyHost: .inherited)
        try menu.preferences.set(initial)
        let originalRecords = try menu.records()
        let firstLaunch = menu.change()
        #expect(!firstLaunch.isEnabled)
        try firstLaunch.begin(hiding: true)
        try firstLaunch.finish()
        #expect(firstLaunch.isEnabled)
        #expect(try menu.preferences.read() == .hidden)

        let nextLaunch = menu.change()
        #expect(nextLaunch.isEnabled)
        try nextLaunch.begin(hiding: true, refresh: true)
        try nextLaunch.finish()
        #expect(try menu.preferences.read() == .hidden)
        try nextLaunch.begin(hiding: false)
        try nextLaunch.finish()
        #expect(!menu.change().isEnabled)
        #expect(try menu.preferences.read() == initial)
        #expect(try menu.records() as NSArray == originalRecords as NSArray)
    }

    @Test func preservesUnrelatedChangesMadeDuringRefresh() throws {
        let menu = try TestMenu()
        let change = menu.change()
        try change.begin(hiding: true)
        #expect(change.isPending)
        #expect(throws: IconError.conflict) { try change.begin(hiding: false) }
        let other = record(for: "example.new", allowed: false)
        try menu.replaceRecords(menu.records() + other)
        try change.finish()
        try change.begin(hiding: false)
        try change.finish()
        #expect(try menu.records() as NSArray == (menu.unrelated + other) as NSArray)
    }

    @Test func aCorruptBackupNeverOverwritesASetting() throws {
        let menu = try TestMenu()
        let initial = try menu.preferences.read()
        menu.storage.store.set(Data([1, 2]), forKey: "originalIconVisibility")
        let change = menu.change()
        #expect(throws: IconError.backup) { try change.begin(hiding: false) }
        #expect(try menu.preferences.read() == initial)
        #expect(!change.isPending)
    }

    @Test func refusesInvalidSystemDataBeforeStarting() throws {
        let menu = try TestMenu()
        try menu.replaceRecords([MenuBarItems.location])
        let change = menu.change()
        #expect(throws: IconError.format) { try change.begin(hiding: true) }
        #expect(!change.isEnabled)
        #expect(!change.isPending)
        #expect(try menu.records().count == 1)
    }
}

private final class InterruptibleMenu: IconPreferenceStore {
    var current = IconVisibility(menuBar: .inherited, host: .visible, anyHost: .inherited)
    var failures = 0

    func read() -> IconVisibility { current }

    func set(_ visibility: IconVisibility) throws {
        current = visibility
        if failures > 0 {
            failures -= 1
            throw IconError.save
        }
    }
}

struct IconFailureTests {
    @Test func initialWriteFailureRevertsTheChange() throws {
        let storage = try TestDefaults()
        let menu = InterruptibleMenu()
        let initial = menu.current
        let change = IconChange(preferences: menu, defaults: storage.store)
        menu.failures = 1
        #expect(throws: IconError.save) { try change.begin(hiding: true) }
        #expect(!change.isEnabled)
        #expect(!change.isPending)
        #expect(menu.current == initial)
    }

    @Test func failedFinalWriteRollsBackTheIntermediateState() throws {
        let storage = try TestDefaults()
        let menu = InterruptibleMenu()
        let initial = menu.current
        let change = IconChange(preferences: menu, defaults: storage.store)
        try change.begin(hiding: true)
        #expect(change.isPending)
        #expect(menu.current == IconVisibility(menuBar: .visible, host: .hidden, anyHost: .hidden))
        menu.failures = 1
        #expect(throws: IconError.save) { try change.finish() }
        #expect(!change.isEnabled)
        #expect(!change.isPending)
        #expect(menu.current == initial)
    }

    @Test func failedRestoreKeepsTheOriginalForRetry() throws {
        let storage = try TestDefaults()
        let menu = InterruptibleMenu()
        let initial = menu.current
        let change = IconChange(preferences: menu, defaults: storage.store)
        try change.begin(hiding: true)
        try change.finish()
        try change.begin(hiding: false)
        menu.failures = 1
        #expect(throws: IconError.save) { try change.finish() }
        #expect(change.isEnabled)
        #expect(menu.current == .hidden)
        let retry = IconChange(preferences: menu, defaults: storage.store)
        try retry.begin(hiding: false)
        try retry.finish()
        #expect(menu.current == initial)
        #expect(!retry.isEnabled)
    }

    @Test func relaunchDuringARefreshKeepsTheFirstBackup() throws {
        let storage = try TestDefaults()
        let menu = InterruptibleMenu()
        let initial = menu.current
        try IconChange(preferences: menu, defaults: storage.store).begin(hiding: true)
        let relaunched = IconChange(preferences: menu, defaults: storage.store)
        try relaunched.begin(hiding: true, refresh: true)
        try relaunched.finish()
        #expect(menu.current == .hidden)
        try relaunched.begin(hiding: false)
        try relaunched.finish()
        #expect(menu.current == initial)
    }
}
