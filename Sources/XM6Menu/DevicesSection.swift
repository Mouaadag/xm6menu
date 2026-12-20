import HeadphoneKit
import SwiftUI

struct DevicesSection: View {
    let devices: [PairedDevice]
    let send: (HeadphoneIntent) -> Void

    var body: some View {
        PanelSection(title: "Devices") {
            ForEach(devices) { device in
                HStack(spacing: 10) {
                    IconBadge(symbol: device.symbolName, style: badgeStyle(for: device))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(device.displayName)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(device.statusLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    switch device.action {
                    case .switchPlayback:
                        Button("Switch") { send(.switchPlayback(to: device.id)) }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                            .accessibilityLabel("Switch playback to \(device.name)")
                    case .connect:
                        Button("Connect") { send(.connectDevice(device.id)) }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                            .accessibilityLabel("Connect \(device.name)")
                    case .none:
                        EmptyView()
                    }
                }
            }
        }
    }

    private func badgeStyle(for device: PairedDevice) -> IconBadge.Style {
        if !device.isConnected { return .dimmed }
        return device.isPlaybackDevice ? .active : .idle
    }
}
