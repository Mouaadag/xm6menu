import AppKit
import HeadphoneKit
import SwiftUI

struct FooterSection: View {
    let store: HeadphoneStore

    @State private var launchesAtLogin = LoginItem.isEnabled
    @State private var loginItemError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: launchBinding) {
                Text("Launch at login")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            if let loginItemError {
                Text(loginItemError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if store.state?.canPowerOff == true {
                    // One click, no confirmation: the headset's own button
                    // turns it back on.
                    Button { store.send(.powerOff) } label: {
                        Label("Power off", systemImage: "power")
                    }
                    .buttonStyle(.glass)
                    .disabled(!store.controlsEnabled)
                }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.glass)
            }
        }
        .onAppear { launchesAtLogin = LoginItem.isEnabled }
    }

    private var launchBinding: Binding<Bool> {
        Binding(
            get: { launchesAtLogin },
            set: { wanted in
                do {
                    try LoginItem.setEnabled(wanted)
                    loginItemError = nil
                } catch {
                    loginItemError = "Could not change the login item: \(error.localizedDescription)"
                }
                // Always show what the system actually holds.
                launchesAtLogin = LoginItem.isEnabled
            }
        )
    }
}
