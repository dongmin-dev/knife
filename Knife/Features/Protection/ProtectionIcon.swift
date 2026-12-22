import Foundation
import OSLog
import Observation

@MainActor
@Observable
final class ProtectionIcon {
    private let access: ControlCenterAccess
    private let change: IconChange
    private let monitor = MenuBarMonitor()
    private let log = Logger(subsystem: "dev.dongmin.Knife", category: "MenuBar")
    private var refresh: Task<Void, Error>?
    private var completion: Task<Void, Error>?
    private var requested = false
    private var paused = false

    private(set) var isEnabled: Bool
    private(set) var isChanging = false
    var needsAccess = false
    var errorMessage: String?

    init(defaults: UserDefaults = .standard, preferences: any IconPreferenceStore = IconPreferences()) {
        access = ControlCenterAccess(defaults: defaults)
        change = IconChange(preferences: preferences, defaults: defaults)
        isEnabled = change.isEnabled
    }

    func setEnabled(_ enabled: Bool) {
        guard !isChanging, enabled != isEnabled else { return }
        errorMessage = nil
        requested = enabled
        do {
            try open()
            apply(hiding: enabled)
        } catch IconError.access {
            access.forget()
            needsAccess = true
        } catch {
            report(error)
        }
    }

    func selectFolder(_ result: Result<URL, Error>) {
        do {
            let folder = try result.get()
            defer { folder.stopAccessingSecurityScopedResource() }
            try access.remember(folder)
            try open()
            apply(hiding: requested)
        } catch CocoaError.userCancelled {
            return
        } catch {
            report(error)
        }
    }

    func resume() {
        paused = false
        guard isEnabled else { return }
        do {
            try open()
            observe()
            scheduleRefresh()
        } catch {
            report(error)
        }
    }

    func pause() {
        paused = true
        refresh?.cancel()
        monitor.stop()
    }

    func refreshIfNeeded() {
        guard isEnabled, !paused, access.isOpen, !isChanging else { return }
        if refresh == nil { scheduleRefresh(force: false) }
    }

    func stop() {
        pause()
        completion?.cancel()
        do { try change.finish() } catch { report(error) }
        if change.isEnabled {
            access.close()
        } else {
            access.forget()
        }
    }

    private func open() throws {
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27 else { throw IconError.unsupported }
        try access.open()
    }

    private func observe() {
        monitor.start { [weak self] event in
            guard let self else { return }
            switch event {
            case .itemChanged:
                self.refreshIfNeeded()
            case .agentRestarted:
                self.scheduleRefresh()
            case .unresponsive:
                self.report(IconError.unresponsive)
            }
        }
    }

    private func scheduleRefresh(force: Bool = true) {
        guard isEnabled, !paused, access.isOpen else { return }
        refresh?.cancel()
        refresh = Task { [weak self] in
            try await Task.sleep(for: .milliseconds(1200))
            guard let self, self.access.isOpen else { return }
            if self.isChanging {
                self.scheduleRefresh(force: force)
            } else {
                self.apply(hiding: true, refresh: force)
            }
        }
    }

    private func apply(hiding: Bool, refresh: Bool = false) {
        self.refresh?.cancel()
        self.refresh = nil
        if !hiding { monitor.cancelVerification() }
        do {
            try change.begin(hiding: hiding, refresh: refresh)
            isEnabled = hiding
            isChanging = change.isPending
            if isChanging {
                completion = Task { [weak self] in
                    try await Task.sleep(for: .milliseconds(250))
                    self?.finish()
                }
            } else {
                didChange()
            }
        } catch {
            didChange()
            report(error)
        }
    }

    private func finish() {
        do {
            let sent = Date()
            try change.finish()
            didChange()
            if isEnabled && !paused { monitor.verifyDelivery(since: sent) }
        } catch {
            didChange()
            report(error)
        }
    }

    private func didChange() {
        isChanging = false
        isEnabled = change.isEnabled
        if isEnabled {
            if !paused { observe() }
        } else {
            monitor.stop()
            access.forget()
        }
    }

    private func report(_ error: Error) {
        if let issue = error as? IconError, issue == .access {
            refresh?.cancel()
            monitor.stop()
            access.forget()
        }
        errorMessage = error.localizedDescription
        log.error("Could not update icon visibility: \(error.localizedDescription)")
    }
}
