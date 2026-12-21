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
        defer { refresh() }
        do {
            if enabled {
                if service.status == .notRegistered { try service.register() }
                switch service.status {
                case .requiresApproval:
                    requestApproval()
                case .enabled:
                    break
                default:
                    error = "Move Knife to Applications and try again."
                }
            } else if service.status == .enabled || service.status == .requiresApproval {
                try service.unregister()
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
