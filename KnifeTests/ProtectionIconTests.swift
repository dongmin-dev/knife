import Foundation
import Testing

@MainActor
struct ProtectionIconTests {
    private struct InaccessibleMenu: IconPreferenceStore {
        func read() throws -> IconVisibility {
            Issue.record("Read attempted without folder access")
            throw IconError.access
        }

        func set(_ visibility: IconVisibility) throws {
            Issue.record("Write attempted without folder access")
            throw IconError.access
        }
    }

    @Test func launchAndCancellationLeaveTheFeatureOff() throws {
        let storage = try TestDefaults()
        let icon = ProtectionIcon(defaults: storage.store, preferences: InaccessibleMenu())
        icon.resume()
        #expect(!icon.needsAccess)
        #expect(!icon.isEnabled)
        #expect(icon.errorMessage == nil)
        icon.setEnabled(true)
        #expect(icon.needsAccess)
        icon.needsAccess = false
        icon.selectFolder(.failure(CocoaError(.userCancelled)))
        #expect(!icon.isEnabled)
        #expect(!icon.isChanging)
        #expect(icon.errorMessage == nil)
        icon.stop()
        #expect(storage.store.data(forKey: "controlCenterBookmark") == nil)
        #expect(storage.store.data(forKey: "originalIconVisibility") == nil)
    }

    @Test func rejectingAWrongFolderAllowsAnotherAttempt() throws {
        let storage = try TestDefaults()
        let icon = ProtectionIcon(defaults: storage.store, preferences: InaccessibleMenu())
        icon.setEnabled(true)
        icon.needsAccess = false
        icon.selectFolder(.success(URL.homeDirectory))
        #expect(!icon.isEnabled)
        #expect(icon.errorMessage == IconError.folder.errorDescription)
        icon.setEnabled(true)
        #expect(icon.errorMessage == nil)
        #expect(icon.needsAccess)
        icon.stop()
    }

    @Test func missingAccessKeepsTheBackupAndLetsTheUserReauthorizeRestoration() throws {
        let storage = try TestDefaults()
        let backup = try PropertyListEncoder().encode(
            IconVisibility(menuBar: .inherited, host: .visible, anyHost: .inherited))
        storage.store.set(backup, forKey: "originalIconVisibility")
        let icon = ProtectionIcon(defaults: storage.store, preferences: InaccessibleMenu())
        icon.resume()
        #expect(icon.isEnabled)
        #expect(icon.errorMessage == IconError.access.errorDescription)
        #expect(!icon.needsAccess)
        icon.setEnabled(false)
        #expect(icon.needsAccess)
        #expect(icon.errorMessage == nil)
        #expect(storage.store.data(forKey: "originalIconVisibility") == backup)
        icon.stop()
    }
}
