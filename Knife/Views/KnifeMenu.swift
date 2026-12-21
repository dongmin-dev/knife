import SwiftUI

struct KnifeMenu: View {
    @Environment(\.openSettings) private var openSettings
    @Bindable var dock: DockRepair
    let icon: ProtectionIcon

    var body: some View {
        Section("Knife") {
            Toggle("Fix the Dock gap", isOn: $dock.isEnabled)
            Toggle("Hide the protection icon", isOn: Binding(get: { icon.isEnabled }, set: toggleIcon))
                .disabled(icon.isChanging || icon.needsAccess)
        }
        Divider()
        Button("Settings…", action: showSettings)
            .keyboardShortcut(",")
        Button("Quit Knife") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func toggleIcon(_ enabled: Bool) {
        icon.setEnabled(enabled)
        if icon.needsAccess || icon.errorMessage != nil { showSettings() }
    }

    private func showSettings() {
        dock.settingsVisible = true
        openSettings()
        NSApp.activate()
    }
}
