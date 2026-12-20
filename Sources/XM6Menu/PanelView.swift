import AppKit
import HeadphoneKit
import SwiftUI

/// The whole panel that opens under the menu bar icon.
///
/// It follows the look of the system's own menu bar modules: the window
/// supplies the Liquid Glass backdrop, sections are separated by hairlines,
/// and glass is kept for the things one presses.
struct PanelView: View {
    static let width: CGFloat = 320
    static let padding: CGFloat = 14

    let store: HeadphoneStore
    var heightLimit: CGFloat? = nil
    @State private var screenHeight = availableHeight()

    private static func availableHeight(on screen: NSScreen? = nil) -> CGFloat {
        let current = screen ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        return (current?.visibleFrame.height ?? 720) - 24
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if store.link == .connected, let alert = store.state?.pendingAlert {
                alertBanner(alert)
            }
            if let status = store.statusText {
                statusBlock(status)
            }
            if let state = store.state {
                ViewThatFits(in: .vertical) {
                    settings(state)
                    ScrollView {
                        settings(state)
                    }
                }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                    if CommandLine.arguments.contains("--check-live") {
                        print("Settings viewport \(size)")
                        fflush(stdout)
                    }
                }
            }
            Divider()
            FooterSection(store: store)
        }
        .padding(Self.padding)
        .frame(width: Self.width)
        .frame(maxHeight: heightLimit ?? screenHeight)
        // MenuBarExtra asks for the minimum height. A scroll view can
        // shrink to almost zero, so report the screen-capped ideal height.
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            if CommandLine.arguments.contains("--check-live") {
                print("Menu panel \(size)")
                fflush(stdout)
            }
        }
        .onAppear {
            screenHeight = Self.availableHeight()
            store.panelDidOpen()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            screenHeight = Self.availableHeight(on: (notification.object as? NSWindow)?.screen)
            store.panelDidOpen()
        }
    }

    private func settings(_ state: HeadphoneState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sections(state)
        }
        .fixedSize(horizontal: false, vertical: true)
        .disabled(!store.controlsEnabled)
    }

    private var header: some View {
        HStack(spacing: 10) {
            IconBadge(symbol: "headphones", style: store.link == .connected ? .active : .idle, diameter: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(store.state?.modelName ?? "WH-1000XM6")
                    .font(.headline)
                if store.link == .connected {
                    Text("Connected")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let state = store.state, let percent = state.batteryPercent {
                HStack(spacing: 4) {
                    Text("\(percent)%")
                        .monospacedDigit()
                    Image(systemName: batterySymbolName(percent: percent, isCharging: state.isCharging))
                        .imageScale(.large)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Battery \(percent)%\(state.isCharging ? ", charging" : "")")
            }
        }
    }

    private func statusBlock(_ status: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if store.link == .starting || store.link == .connecting {
                    ProgressView().controlSize(.small)
                }
                Text(status)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if store.showsConnectButton {
                Button("Connect to this Mac") { store.send(.connectToThisMac) }
                    .buttonStyle(.glassProminent)
            }
            if case .chooseHeadset(let choices) = store.link {
                Menu("Choose headphones") {
                    ForEach(choices) { choice in
                        Button("\(choice.name) (…\(choice.id.suffix(5)))") {
                            store.send(.selectHeadset(choice.id))
                        }
                    }
                }
                .fixedSize()
            }
            if store.showsReconnectButton {
                Button("Reconnect") { store.send(.reconnect) }
                    .buttonStyle(.glassProminent)
            }
        }
    }

    /// A question from the headset that must be answered before anything else.
    private func alertBanner(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                Text(text)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { store.send(.answerAlert(accept: false)) }
                    .buttonStyle(.glass)
                Button("Continue") { store.send(.answerAlert(accept: true)) }
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// One block per feature the headset offers, in the order of the Sony app.
    @ViewBuilder
    private func sections(_ state: HeadphoneState) -> some View {
        if let noise = state.noise {
            NoiseSection(noise: noise, send: store.send)
        }
        if state.listening != nil || state.equalizer != nil {
            Divider()
        }
        if let listening = state.listening {
            ListeningSection(listening: listening, send: store.send)
        }
        if let equalizer = state.equalizer {
            EqualizerSection(equalizer: equalizer, send: store.send)
        }
        if let devices = state.devices {
            Divider()
            DevicesSection(devices: devices, send: store.send)
        }
        if let connection = state.connection {
            Divider()
            ConnectionSection(connection: connection, send: store.send)
        }
    }
}

/// A titled block of the panel.
struct PanelSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SectionTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

/// A setting on one line: its name on the left, its control on the right.
struct SettingRow<Control: View>: View {
    let title: String
    @ViewBuilder var control: Control

    var body: some View {
        HStack {
            SectionTitle(title)
            Spacer(minLength: 8)
            control
        }
    }
}

/// A round glyph, as the system's menu bar modules use for devices and modes.
struct IconBadge: View {
    enum Style {
        /// In use: filled with the accent colour.
        case active
        /// Available but not in use.
        case idle
        /// Not available right now.
        case dimmed
    }

    let symbol: String
    let style: Style
    var diameter: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: diameter * 0.46, weight: .medium))
            .foregroundStyle(foreground)
            .frame(width: diameter, height: diameter)
            .background(background, in: Circle())
            .accessibilityHidden(true)
    }

    private var foreground: AnyShapeStyle {
        switch style {
        case .active: return AnyShapeStyle(.white)
        case .idle: return AnyShapeStyle(.primary)
        case .dimmed: return AnyShapeStyle(.tertiary)
        }
    }

    private var background: AnyShapeStyle {
        switch style {
        case .active: return AnyShapeStyle(.tint)
        case .idle: return AnyShapeStyle(.quaternary)
        case .dimmed: return AnyShapeStyle(.quaternary.opacity(0.5))
        }
    }
}
