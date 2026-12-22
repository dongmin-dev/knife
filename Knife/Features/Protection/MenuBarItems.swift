import Foundation

enum IconError: LocalizedError {
    case unsupported, folder, access, format, conflict, save, backup, unresponsive

    var errorDescription: String? {
        switch self {
        case .unsupported:
            "This menu bar setting is only supported on macOS 27."
        case .folder:
            "Select only the Preferences folder in Control Center’s Library."
        case .access:
            "Knife needs access to Control Center’s Preferences folder. Select the folder again."
        case .format:
            "Knife doesn’t recognize this version of the menu bar settings."
        case .conflict:
            "Menu bar settings changed while Knife was saving them. Try again."
        case .save:
            "The menu bar setting couldn’t be saved. Try again."
        case .backup:
            "Knife couldn’t read the saved icon settings. No changes were made."
        case .unresponsive:
            "The setting was saved, but the menu bar didn’t respond. Turn icon hiding off and back on to retry."
        }
    }
}

enum Visibility: String, Codable {
    case inherited, visible, hidden

    init(_ value: Any?) throws {
        guard let value else {
            self = .inherited
            return
        }
        guard let boolean = value as? NSNumber, CFGetTypeID(boolean) == CFBooleanGetTypeID() else {
            throw IconError.format
        }
        self = boolean.boolValue ? .visible : .hidden
    }

    var value: Bool? {
        switch self {
        case .inherited: nil
        case .visible: true
        case .hidden: false
        }
    }
}

struct MenuBarItems {
    static let agent = "com.apple.accessibility.AXVisualSupportAgent"
    static let location = ["bundle": ["_0": agent]]

    private let entries: [[String: Any]]
    private var index: Int?
    private(set) var visibility: Visibility = .inherited

    init(_ data: Data) throws {
        guard let pairs = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Any]],
            !pairs.isEmpty, pairs.count.isMultiple(of: 2)
        else { throw IconError.format }

        entries = pairs
        for offset in stride(from: 0, to: pairs.count, by: 2) {
            let key = pairs[offset] as NSDictionary
            let record = pairs[offset + 1]
            guard key.count > 0, let location = record["location"] as? NSDictionary, key == location,
                let allowed = record["isAllowed"]
            else { throw IconError.format }
            let setting = try Visibility(allowed)
            if let bundle = key["bundle"] as? NSDictionary, bundle["_0"] as? String == Self.agent {
                guard key.isEqual(to: Self.location), index == nil else { throw IconError.format }
                index = offset
                visibility = setting
            }
        }
    }

    func settingVisibility(_ setting: Visibility) throws -> Data {
        var result = entries
        if let value = setting.value {
            if let index {
                result[index + 1]["isAllowed"] = value
            } else {
                let key = Self.location
                result.append(key)
                result.append(["location": key, "menuItemLocations": [key], "isAllowed": value])
            }
        } else if let index {
            guard result.count > 2 else { throw IconError.format }
            result.removeSubrange(index...index + 1)
        }
        return try PropertyListSerialization.data(fromPropertyList: result, format: .binary, options: 0)
    }
}
