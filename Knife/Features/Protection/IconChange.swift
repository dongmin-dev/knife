import Foundation

protocol IconPreferenceStore {
    func read() throws -> IconVisibility
    func set(_ visibility: IconVisibility) throws
}

final class IconChange {
    private struct Update {
        let previous: IconVisibility
        let target: IconVisibility
        let firstUse: Bool
        let restoring: Bool

        func needsRefresh(force: Bool) -> Bool {
            if !force && previous == target { return false }
            return restoring ? target.menuBar == .inherited : true
        }
    }

    private let preferences: any IconPreferenceStore
    private let defaults: UserDefaults
    private let backupKey = "originalIconVisibility"
    private var pending: Update?

    var isEnabled: Bool { defaults.object(forKey: backupKey) != nil }
    var isPending: Bool { pending != nil }

    init(preferences: any IconPreferenceStore = IconPreferences(), defaults: UserDefaults = .standard) {
        self.preferences = preferences
        self.defaults = defaults
    }

    func begin(hiding: Bool, refresh: Bool = false) throws {
        guard !isPending else { throw IconError.conflict }
        guard hiding || isEnabled else { return }
        let current = try preferences.read()
        let firstUse = !isEnabled
        let original = try loadOrSaveOriginal(current)
        let update = Update(
            previous: current, target: hiding ? .hidden : original, firstUse: firstUse, restoring: !hiding)
        pending = update

        if update.needsRefresh(force: refresh) {
            try write(IconVisibility(menuBar: .visible, host: update.target.host))
        } else {
            try finish()
        }
    }

    func finish() throws {
        guard let pending else { return }
        try write(pending.target)
        if pending.restoring { defaults.removeObject(forKey: backupKey) }
        self.pending = nil
    }

    private func loadOrSaveOriginal(_ current: IconVisibility) throws -> IconVisibility {
        if !isEnabled {
            defaults.set(try PropertyListEncoder().encode(current), forKey: backupKey)
            return current
        }
        guard let data = defaults.data(forKey: backupKey),
            let saved = try? PropertyListDecoder().decode(IconVisibility.self, from: data)
        else { throw IconError.backup }
        return saved
    }

    private func write(_ value: IconVisibility) throws {
        do {
            try preferences.set(value)
        } catch {
            guard let pending else { throw error }
            self.pending = nil
            try preferences.set(pending.previous)
            if pending.firstUse { defaults.removeObject(forKey: backupKey) }
            throw error
        }
    }
}
