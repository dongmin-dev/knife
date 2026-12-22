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

        if update.needsRefresh(force: refresh || firstUse) {
            var intermediate = update.target
            intermediate.menuBar = .visible
            try write(intermediate)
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
        guard isEnabled else { return try save(current) }
        guard let data = defaults.data(forKey: backupKey) else { throw IconError.backup }
        let decoder = PropertyListDecoder()
        if let saved = try? decoder.decode(IconVisibility.self, from: data) { return saved }
        guard let legacy = try? decoder.decode([String: Visibility].self, from: data),
            legacy.count == 2, let menuBar = legacy["menuBar"], let host = legacy["host"]
        else { throw IconError.backup }
        return try save(IconVisibility(menuBar: menuBar, host: host, anyHost: current.anyHost))
    }

    private func save(_ original: IconVisibility) throws -> IconVisibility {
        defaults.set(try PropertyListEncoder().encode(original), forKey: backupKey)
        return original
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
