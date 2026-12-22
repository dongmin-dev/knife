import OSLog
import Observation
import ServiceManagement

@MainActor
protocol LoginService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginService {}

@MainActor
@Observable
final class LoginItem {
    private let log = Logger(subsystem: "dev.dongmin.Knife", category: "Login")
    private let service: any LoginService
    private let requestApproval: () -> Void
    private(set) var isEnabled = false
    var error: String?

    init(
        service: any LoginService = SMAppService.mainApp,
        requestApproval: @escaping () -> Void = SMAppService.openSystemSettingsLoginItems
    ) {
        self.service = service
        self.requestApproval = requestApproval
    }

    func refresh() {
        isEnabled = service.status == .enabled
    }

    func setEnabled(_ enabled: Bool) {
        error = nil
        let before = service.status
        do {
            if enabled && (before == .notRegistered || before == .notFound) {
                try service.register()
            } else if !enabled && (before == .enabled || before == .requiresApproval) {
                try service.unregister()
            }
        } catch {
            self.error = error.localizedDescription
        }
        let after = service.status
        log.notice("Open at Login requested: \(enabled), status: \(before.rawValue) → \(after.rawValue)")
        isEnabled = after == .enabled
        if enabled && after == .requiresApproval {
            error = nil
            requestApproval()
        } else if isEnabled == enabled && after != .requiresApproval {
            error = nil
        } else if error == nil {
            error = "macOS didn’t confirm the change. Check Login Items in System Settings and try again."
        }
    }
}
