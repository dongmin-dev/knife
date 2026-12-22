import AppKit
import OSLog

struct AgentHistory {
    private var seen: [pid_t] = []

    mutating func containsNewProcess(_ processes: Set<pid_t>) -> Bool {
        let new = processes.filter { $0 > 0 && !seen.contains($0) }
        guard !new.isEmpty else { return false }
        seen.append(contentsOf: new)
        seen = Array(seen.suffix(8))
        return true
    }
}

@MainActor
final class MenuBarMonitor {
    enum Event {
        case agentRestarted, itemChanged, unresponsive
    }

    private let file = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Preferences/\(MenuBarItems.agent).plist")
    private var history = AgentHistory()
    private var observation: NSKeyValueObservation?
    private var source: DispatchSourceFileSystemObject?
    private var retry: Task<Void, Error>?
    private var verification: Task<Void, Error>?
    private var recovery = MenuBarRecovery()
    private let log = Logger(subsystem: "dev.dongmin.Knife", category: "MenuBar")
    private var changed: ((Event) -> Void)?

    func start(onChange: @escaping (Event) -> Void) {
        guard observation == nil else { return }
        changed = onChange
        _ = history.containsNewProcess(agents())
        observation = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
            Task { @MainActor in
                guard let self, self.history.containsNewProcess(self.agents()) else { return }
                self.watchFile()
                self.changed?(.agentRestarted)
            }
        }
        watchFile()
    }

    func stop() {
        changed = nil
        observation = nil
        cancelVerification()
        retry?.cancel()
        source?.cancel()
        source = nil
    }

    func cancelVerification() {
        verification?.cancel()
        verification = nil
    }

    func verifyDelivery(since date: Date) {
        cancelVerification()
        guard
            let agent = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent")
                .first(where: {
                    $0.executableURL?.path
                        == "/System/Library/CoreServices/MenuBarAgent.app/Contents/MacOS/MenuBarAgent"
                        && !$0.isTerminated
                })
        else { return }
        verification = Task { [weak self] in
            try await Task.sleep(for: .seconds(1))
            let delivery = await MenuBarDelivery.check(process: agent.processIdentifier, since: date)
            try Task.checkCancellation()
            guard let self, self.changed != nil, !agent.isTerminated else { return }
            switch self.recovery.action(for: delivery) {
            case .none:
                self.log.info("Menu bar preference delivery: \(String(describing: delivery), privacy: .public)")
            case .reload:
                self.log.notice("Refreshing an unresponsive menu bar")
                if !agent.terminate() { self.changed?(.unresponsive) }
            case .reportFailure:
                self.changed?(.unresponsive)
            }
        }
    }

    private func agents() -> Set<pid_t> {
        let identifiers = [("com.apple.MenuBarAgent", "MenuBarAgent"), (MenuBarItems.agent, "AXVisualSupportAgent")]
        return Set(
            identifiers.flatMap { identifier, name in
                NSRunningApplication.runningApplications(withBundleIdentifier: identifier).compactMap { app -> pid_t? in
                    guard !app.isTerminated, let url = app.executableURL,
                        url.path.hasPrefix("/System/Library/"), url.lastPathComponent == name
                    else { return nil }
                    return app.processIdentifier
                }
            })
    }

    private func watchFile(attempts: Int = 3) {
        retry?.cancel()
        source?.cancel()
        source = nil
        guard changed != nil else { return }
        let descriptor = open(file.path, O_EVTONLY | O_CLOEXEC | O_NOFOLLOW)
        guard descriptor >= 0 else {
            if attempts > 0 {
                retry = Task { [weak self] in
                    try await Task.sleep(for: .seconds(2))
                    self?.watchFile(attempts: attempts - 1)
                }
            }
            return
        }
        let events = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .delete, .rename, .revoke], queue: .main
        )
        events.setCancelHandler { close(descriptor) }
        events.setEventHandler { [weak self] in
            self?.watchFile()
            self?.changed?(.itemChanged)
        }
        source = events
        events.resume()
    }
}
