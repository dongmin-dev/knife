import AppKit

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
        case agentRestarted, itemChanged
    }

    private let file = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Preferences/\(MenuBarItems.agent).plist")
    private var history = AgentHistory()
    private var observation: NSKeyValueObservation?
    private var source: DispatchSourceFileSystemObject?
    private var retry: Task<Void, Error>?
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
        retry?.cancel()
        source?.cancel()
        source = nil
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
