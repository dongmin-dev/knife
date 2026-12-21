import AppKit
import OSLog
import Observation

@MainActor
@Observable
final class DockRepair {
    private let defaults: UserDefaults
    private let layouts: @MainActor () -> [DockLayout]
    private let systemIsBusy: @MainActor () -> Bool
    private let activate: @MainActor (NSApplication.ActivationPolicy) -> Bool
    private let log = Logger(subsystem: "dev.dongmin.Knife", category: "Dock")

    private var pending: Task<Void, Error>?
    private var nextAttempt = ContinuousClock.now
    private var repairing = false
    private var awake = true
    private(set) var lastRepair: Date?

    var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: "fixDockGap")
            schedule()
        }
    }

    var settingsVisible = false {
        didSet {
            guard settingsVisible != oldValue else { return }
            _ = activate(settingsVisible ? .regular : .accessory)
            schedule()
        }
    }

    init(
        defaults: UserDefaults = .standard,
        layouts: @escaping @MainActor () -> [DockLayout] = DockLayout.current,
        systemIsBusy: @escaping @MainActor () -> Bool = DockLayout.systemIsBusy,
        activate: @escaping @MainActor (NSApplication.ActivationPolicy) -> Bool = { NSApp.setActivationPolicy($0) }
    ) {
        self.defaults = defaults
        self.layouts = layouts
        self.systemIsBusy = systemIsBusy
        self.activate = activate
        isEnabled = defaults.bool(forKey: "fixDockGap")
        lastRepair = defaults.object(forKey: "lastDockRepair") as? Date
    }

    func pause() {
        awake = false
        pending?.cancel()
    }

    func resume() {
        awake = true
        schedule(after: .milliseconds(1200))
    }

    func screenChanged() {
        if !repairing { schedule() }
    }

    private func schedule(after delay: Duration = .milliseconds(400)) {
        pending?.cancel()
        guard isEnabled, awake, !settingsVisible else { return }
        pending = Task { [weak self] in
            try await Task.sleep(for: delay)
            try await self?.check()
        }
    }

    private func check() async throws {
        while let candidate = layouts().first(where: \.hasGap) {
            if systemIsBusy() {
                try await Task.sleep(for: .milliseconds(550))
                continue
            }
            try await Task.sleep(until: max(.now + .milliseconds(720), nextAttempt), clock: .continuous)
            guard layouts().contains(candidate), !systemIsBusy() else { continue }

            nextAttempt = .now + .seconds(15)
            repairing = true
            defer { repairing = false }
            guard activate(.regular) else {
                log.error("Could not request a Dock layout update.")
                return
            }
            do {
                try await Task.sleep(for: .milliseconds(850))
            } catch {
                if !settingsVisible { _ = activate(.accessory) }
                throw error
            }
            _ = activate(.accessory)
            try await Task.sleep(for: .milliseconds(1100))
            if layouts().contains(where: { $0.recovered(from: candidate) }) {
                lastRepair = Date()
                defaults.set(lastRepair, forKey: "lastDockRepair")
                log.notice("Restored the window area above the hidden Dock.")
            }
            return
        }
    }
}
