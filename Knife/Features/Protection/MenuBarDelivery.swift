import Foundation
import OSLog

enum MenuBarDelivery: Sendable {
    case received, missed, unavailable

    static func check(process: pid_t, since date: Date) async -> Self {
        await Task.detached(priority: .utility) {
            do {
                let store = try OSLogStore.local()
                let filter = NSPredicate(
                    format: "processIdentifier == %d AND subsystem == %@ AND category == %@ AND eventMessage == %@",
                    process, "com.apple.ControlCenter", "SystemItemMenuBarPreferences",
                    "Preferences: changed 'trackedApplications'")
                let entries = try store.getEntries(at: store.position(date: date), matching: filter)
                return entries.contains { $0.date >= date } ? Self.received : .missed
            } catch {
                return Self.unavailable
            }
        }.value
    }
}

struct MenuBarRecovery {
    enum Action {
        case none, reload, reportFailure
    }

    private var retried = false

    mutating func action(for delivery: MenuBarDelivery) -> Action {
        switch delivery {
        case .received:
            retried = false
            return .none
        case .unavailable:
            return .none
        case .missed:
            guard !retried else { return .reportFailure }
            retried = true
            return .reload
        }
    }
}
