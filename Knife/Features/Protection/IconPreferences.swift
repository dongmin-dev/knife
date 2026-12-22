import Foundation

struct IconVisibility: Codable, Equatable {
    var menuBar: Visibility
    let host: Visibility
    let anyHost: Visibility

    static let hidden = Self(menuBar: .hidden, host: .hidden, anyHost: .hidden)
}

struct IconPreferences: IconPreferenceStore {
    private let items: Preference
    private let host: Preference
    private let anyHost: Preference

    init(
        controlCenter: String = ControlCenterAccess.folder.appendingPathComponent("group.com.apple.controlcenter").path,
        agent: String = MenuBarItems.agent
    ) {
        items = Preference(domain: controlCenter, key: "trackedApplications", scope: kCFPreferencesAnyHost)
        let visibilityKey = "NSStatusItem VisibleCC Item-0"
        host = Preference(domain: agent, key: visibilityKey, scope: kCFPreferencesCurrentHost)
        anyHost = Preference(domain: agent, key: visibilityKey, scope: kCFPreferencesAnyHost)
    }

    func read() throws -> IconVisibility {
        let menu = try MenuBarItems(data())
        return try IconVisibility(
            menuBar: menu.visibility, host: Visibility(host.read()), anyHost: Visibility(anyHost.read()))
    }

    func set(_ visibility: IconVisibility) throws {
        let current = try read()
        if current.host != visibility.host { try host.write(visibility.host.value as CFPropertyList?) }
        if current.anyHost != visibility.anyHost { try anyHost.write(visibility.anyHost.value as CFPropertyList?) }
        try setMenuBar(visibility.menuBar)
        guard try read() == visibility else { throw IconError.save }
    }

    private func data() throws -> Data {
        guard let data = try items.read() as? Data else { throw IconError.access }
        return data
    }

    private func setMenuBar(_ visibility: Visibility) throws {
        for _ in 0..<3 {
            let original = try data()
            let menu = try MenuBarItems(original)
            guard menu.visibility != visibility else { return }
            let updated = try menu.settingVisibility(visibility)
            guard try data() == original else { continue }
            try items.write(updated as CFData)
            return
        }
        throw IconError.conflict
    }
}

private struct Preference {
    let domain: String
    let key: String
    let scope: CFString

    func read() throws -> CFPropertyList? {
        guard CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, scope) else {
            throw IconError.access
        }
        return CFPreferencesCopyValue(key as CFString, domain as CFString, kCFPreferencesCurrentUser, scope)
    }

    func write(_ value: CFPropertyList?) throws {
        CFPreferencesSetValue(key as CFString, value, domain as CFString, kCFPreferencesCurrentUser, scope)
        guard CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, scope) else {
            throw IconError.save
        }
    }
}
