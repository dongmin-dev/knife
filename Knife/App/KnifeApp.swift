import SwiftUI

@main
struct KnifeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            KnifeMenu(dock: delegate.dock, icon: delegate.icon)
        } label: {
            Image(systemName: "menubar.dock.rectangle")
                .accessibilityLabel("Knife")
                .help("Knife")
        }

        Settings {
            SettingsView(dock: delegate.dock, icon: delegate.icon, login: delegate.login)
                .navigationTitle("Knife Settings")
                .onAppear {
                    delegate.dock.settingsVisible = true
                    NSApp.activate()
                }
                .task {
                    while !Task.isCancelled {
                        delegate.login.refresh()
                        try? await Task.sleep(for: .seconds(2), tolerance: .milliseconds(200))
                    }
                }
                .onDisappear { delegate.dock.settingsVisible = false }
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(CommandLine.arguments.contains("--settings") ? .presented : .suppressed)
        .restorationBehavior(.disabled)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let dock = DockRepair()
    let icon = ProtectionIcon()
    let login = LoginItem()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let workspace = NSWorkspace.shared.notificationCenter
        for event in [
            NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification,
        ] {
            workspace.addObserver(self, selector: #selector(pause), name: event, object: nil)
        }
        for event in [
            NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification,
        ] {
            workspace.addObserver(self, selector: #selector(resume), name: event, object: nil)
        }
        workspace.addObserver(
            self, selector: #selector(screenChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(resume), name: .init("com.apple.screenIsUnlocked"), object: nil
        )
        resume()
    }

    @objc private func pause() {
        dock.pause()
        icon.pause()
    }

    @objc private func resume() {
        dock.resume()
        icon.resume()
    }

    @objc private func screenChanged() {
        dock.screenChanged()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        dock.screenChanged()
        icon.refreshIfNeeded()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        login.refresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        dock.pause()
        icon.stop()
    }
}
