import Foundation

final class TestDefaults {
    let name = "dev.dongmin.KnifeTests.\(UUID().uuidString)"
    let store: UserDefaults

    init() throws {
        guard let suite = UserDefaults(suiteName: name) else { throw CocoaError(.fileWriteUnknown) }
        store = suite
    }

    deinit {
        store.removePersistentDomain(forName: name)
    }
}
