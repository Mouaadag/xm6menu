import HeadphoneKit
import SwiftUI

struct ListeningSection: View {
    let listening: Listening
    let send: (HeadphoneIntent) -> Void

    var body: some View {
        SettingRow(title: "Listening mode") {
            Picker("Listening mode", selection: modeBinding) {
                ForEach(listening.options, id: \.mode) { option in
                    Text(option.mode.label)
                        .tag(ListeningMode?.some(option.mode))
                        .disabled(!option.isAvailable)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
        }
    }

    private var modeBinding: Binding<ListeningMode?> {
        Binding(
            get: { listening.mode },
            set: { if let mode = $0, mode != listening.mode { send(.setListeningMode(mode)) } }
        )
    }
}
