import HeadphoneKit
import SwiftUI

struct ConnectionSection: View {
    let connection: ConnectionSetting
    let send: (HeadphoneIntent) -> Void

    var body: some View {
        PanelSection(title: "Bluetooth connection") {
            Picker("Bluetooth connection", selection: priorityBinding) {
                Text("Priority on sound quality").tag(ConnectionPriority?.some(.soundQuality))
                Text("Priority on stable connection").tag(ConnectionPriority?.some(.stableConnection))
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
        }
    }

    private var priorityBinding: Binding<ConnectionPriority?> {
        Binding(
            get: { connection.priority },
            set: { if let priority = $0, priority != connection.priority { send(.setConnectionPriority(priority)) } }
        )
    }
}
