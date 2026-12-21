import AppKit
import Testing

@MainActor
struct DockRepairTests {
    @MainActor
    final class Desktop {
        var screens = [layout()]
        var busy = false
        var policies: [NSApplication.ActivationPolicy] = []
        var allowChange = true
        let defaults: TestDefaults

        init() throws {
            defaults = try TestDefaults()
        }

        func repair() -> DockRepair {
            DockRepair(
                defaults: defaults.store, layouts: { self.screens }, systemIsBusy: { self.busy },
                activate: { policy in
                    self.policies.append(policy)
                    return self.allowChange
                }
            )
        }

        func waitForRefresh() async throws {
            let deadline = ContinuousClock.now + .seconds(5)
            while policies.isEmpty, .now < deadline {
                try await Task.sleep(for: .milliseconds(25))
            }
            try #require(policies == [.regular])
        }
    }

    @Test func verifiesSuccessfulRepairAndPersistsIt() async throws {
        let desktop = try Desktop()
        let repair = desktop.repair()
        #expect(!repair.isEnabled)
        #expect(repair.lastRepair == nil)
        repair.isEnabled = true
        try await desktop.waitForRefresh()
        desktop.screens = [layout(bottom: 0)]
        repair.screenChanged()
        try await Task.sleep(for: .milliseconds(2250))
        #expect(desktop.policies == [.regular, .accessory])
        let timestamp = try #require(repair.lastRepair)
        let nextLaunch = desktop.repair()
        #expect(nextLaunch.isEnabled)
        #expect(nextLaunch.lastRepair == timestamp)
    }

    @Test func ignoresTransientAndBusyLayouts() async throws {
        let desktop = try Desktop()
        let repair = desktop.repair()
        desktop.busy = true
        repair.isEnabled = true
        try await Task.sleep(for: .milliseconds(1400))
        #expect(desktop.policies.isEmpty)
        desktop.busy = false
        desktop.screens = [layout(bottom: 0)]
        try await Task.sleep(for: .milliseconds(1300))
        #expect(desktop.policies.isEmpty)
        #expect(repair.lastRepair == nil)
    }

    @Test func disablingWhileRefreshingRemovesTheTemporaryDockIcon() async throws {
        let desktop = try Desktop()
        let repair = desktop.repair()
        repair.isEnabled = true
        try await desktop.waitForRefresh()
        repair.isEnabled = false
        try await Task.sleep(for: .milliseconds(100))
        #expect(desktop.policies == [.regular, .accessory])
        #expect(repair.lastRepair == nil)
        #expect(!desktop.repair().isEnabled)
    }

    @Test func openingSettingsDuringARepairKeepsKnifeInTheDock() async throws {
        let desktop = try Desktop()
        let repair = desktop.repair()
        repair.isEnabled = true
        try await desktop.waitForRefresh()
        repair.settingsVisible = true
        try await Task.sleep(for: .seconds(1))
        #expect(!desktop.policies.contains(.accessory))
        repair.isEnabled = false
        repair.settingsVisible = false
        #expect(desktop.policies.last == .accessory)
        #expect(repair.lastRepair == nil)
    }

    @Test func neverReportsAnUnresolvedGapAsRepaired() async throws {
        let desktop = try Desktop()
        let repair = desktop.repair()
        repair.isEnabled = true
        try await desktop.waitForRefresh()
        try await Task.sleep(for: .milliseconds(2250))
        #expect(desktop.policies == [.regular, .accessory])
        #expect(repair.lastRepair == nil)
    }

    @Test func aRejectedLayoutRefreshDoesNotRecordARepair() async throws {
        let desktop = try Desktop()
        desktop.allowChange = false
        let repair = desktop.repair()
        repair.isEnabled = true
        try await desktop.waitForRefresh()
        #expect(repair.lastRepair == nil)
        #expect(desktop.policies == [.regular])
    }

    @Test func sleepCancelsAPendingRepair() async throws {
        let desktop = try Desktop()
        let repair = desktop.repair()
        repair.isEnabled = true
        repair.pause()
        repair.screenChanged()
        try await Task.sleep(for: .milliseconds(1250))
        #expect(desktop.policies.isEmpty)
    }
}
