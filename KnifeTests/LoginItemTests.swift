import ServiceManagement
import Testing

@MainActor
struct LoginItemTests {
    private final class Service: LoginService {
        var status = SMAppService.Status.notRegistered
        var approvals = 0
        var registrations = 0
        var nextStatus = SMAppService.Status.enabled
        var denied = false

        func register() throws {
            if denied { throw CocoaError(.fileWriteNoPermission) }
            registrations += 1
            status = nextStatus
        }

        func unregister() throws {
            if denied { throw CocoaError(.fileWriteNoPermission) }
            status = .notRegistered
        }

        func item() -> LoginItem {
            LoginItem(service: self) { self.approvals += 1 }
        }
    }

    @Test(arguments: [SMAppService.Status.notRegistered, .notFound])
    func registersOnlyOnRequestAndReflectsExternalChanges(initial: SMAppService.Status) {
        let service = Service()
        service.status = initial
        let login = service.item()
        login.refresh()
        #expect(!login.isEnabled)
        #expect(service.registrations == 0)
        login.setEnabled(true)
        login.setEnabled(true)
        #expect(login.isEnabled)
        #expect(service.registrations == 1)
        service.status = .notRegistered
        login.refresh()
        #expect(!login.isEnabled)
    }

    @Test func firstRegistrationCanRequireApproval() {
        let service = Service()
        service.status = .notFound
        service.nextStatus = .requiresApproval
        let login = service.item()
        login.setEnabled(true)
        #expect(service.registrations == 1)
        #expect(service.approvals == 1)
        #expect(!login.isEnabled)
        #expect(login.error == nil)
    }

    @Test func canRegisterAgainAfterSystemSettingsRemovesAnEntry() {
        let service = Service()
        let login = service.item()
        login.setEnabled(true)
        #expect(login.isEnabled)
        service.status = .notFound
        login.refresh()
        #expect(!login.isEnabled)
        #expect(service.registrations == 1)
        login.setEnabled(true)
        #expect(login.isEnabled)
        #expect(service.registrations == 2)
    }

    @Test func anUnavailableRegistrationDoesNotClaimSuccessOrAssumeAnInstallLocation() {
        let service = Service()
        service.nextStatus = .notFound
        let login = service.item()
        login.setEnabled(true)
        #expect(!login.isEnabled)
        #expect(service.registrations == 1)
        #expect(login.error != nil)
        #expect(login.error?.contains("Move Knife") == false)
    }

    @Test func pendingApprovalIsNotShownAsEnabled() {
        let service = Service()
        service.status = .requiresApproval
        let login = service.item()
        login.setEnabled(true)
        #expect(!login.isEnabled)
        #expect(service.approvals == 1)
        #expect(service.registrations == 0)
        service.status = .enabled
        login.refresh()
        #expect(login.isEnabled)
        login.setEnabled(false)
        #expect(!login.isEnabled)
        #expect(service.status == .notRegistered)
    }

    @Test func failedOperationsKeepTheActualSystemState() {
        let service = Service()
        let login = service.item()
        service.denied = true
        login.setEnabled(true)
        #expect(!login.isEnabled)
        #expect(login.error != nil)
        service.status = .enabled
        login.setEnabled(false)
        #expect(login.isEnabled)
        #expect(login.error != nil)
        service.denied = false
        login.setEnabled(false)
        #expect(!login.isEnabled)
        #expect(login.error == nil)
    }
}
