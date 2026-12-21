import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Bindable var dock: DockRepair
    @Bindable var icon: ProtectionIcon
    @Bindable var login: LoginItem
    @State private var choosingFolder = false

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                SettingsRow(
                    title: "Fix the Dock gap", symbol: "dock.rectangle", tint: .blue,
                    detail:
                        "Restore full window height if Mission Control leaves a gap where the hidden Dock would be.",
                    isOn: $dock.isEnabled
                )
                .frame(minHeight: 70)
                .overlay(alignment: .bottom) { Divider().padding(.horizontal, 10) }
                SettingsRow(
                    title: "Hide the protection icon", symbol: "menubar.rectangle", tint: .indigo,
                    detail: "Hide System & App Protection Override in the menu bar.\nApp permissions stay the same.",
                    isOn: Binding(get: { icon.isEnabled }, set: icon.setEnabled)
                )
                .frame(minHeight: 70)
                .disabled(icon.isChanging)
            }
            .settingsGroup()

            SettingsRow(
                title: "Open at Login", symbol: "power.circle.fill", tint: .gray,
                detail: "Show Knife in the menu bar when you log in.",
                isOn: Binding(get: { login.isEnabled }, set: login.setEnabled)
            )
            .frame(minHeight: 52)
            .settingsGroup()

            HStack {
                RepairStatus(date: dock.lastRepair)
                    .padding(.leading, 2)
                Spacer()
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Text("Quit Knife").frame(minWidth: 71)
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 3)
        }
        .padding(20)
        .frame(width: 480)
        .alert(
            icon.isEnabled ? "Restore the menu bar icon?" : "Hide the menu bar icon?", isPresented: $icon.needsAccess
        ) {
            Button("Cancel", role: .cancel) {}
            Button("Continue…") { choosingFolder = true }
                .keyboardShortcut(.defaultAction)
        } message: {
            Text(
                "To \(icon.isEnabled ? "restore" : "hide") the icon, Knife needs read and write access to Control Center’s Preferences folder. Select just that folder in the next window."
            )
        }
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder], onCompletion: icon.selectFolder)
        .fileDialogDefaultDirectory(ControlCenterAccess.folder)
        .fileDialogConfirmationLabel("Allow Access")
        .fileDialogMessage("Choose Control Center’s Preferences folder.")
        .alert("Couldn’t update the menu bar", errorMessage: $icon.errorMessage)
        .alert("Couldn’t change Open at Login", errorMessage: $login.error)
    }
}

private struct RepairStatus: View {
    let date: Date?

    var body: some View {
        Group {
            if let date {
                TimelineView(.everyMinute) { _ in
                    Text("Last Dock repair · \(date, formatter: Self.formatter)")
                }
            } else {
                Text("Close Settings to keep Knife in the menu bar.")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()
}

extension View {
    fileprivate func settingsGroup() -> some View {
        background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 11))
    }

    fileprivate func alert(_ title: String, errorMessage: Binding<String?>) -> some View {
        let presented = Binding(
            get: { errorMessage.wrappedValue != nil }, set: { if !$0 { errorMessage.wrappedValue = nil } })
        return alert(title, isPresented: presented) {
            Button("OK") {}
        } message: {
            Text(errorMessage.wrappedValue ?? "")
        }
    }
}
