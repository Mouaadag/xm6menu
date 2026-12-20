import HeadphoneKit
import SwiftUI

struct NoiseSection: View {
    let noise: NoiseControl
    let send: (HeadphoneIntent) -> Void

    private static let modes: [(mode: NoiseMode, title: String, symbol: String)] = [
        (.cancelling, "Noise Cancelling", "waveform.slash"),
        (.ambient, "Ambient Sound", "person.wave.2.fill"),
        (.off, "Off", "circle.slash"),
    ]

    var body: some View {
        PanelSection(title: "Noise control") {
            // Three round glass buttons, like the noise control of the
            // system's own headphone panel.
            GlassEffectContainer(spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Self.modes, id: \.mode) { entry in
                        ModeButton(
                            title: entry.title,
                            symbol: entry.symbol,
                            isSelected: noise.mode == entry.mode,
                            action: { if noise.mode != entry.mode { send(.setNoiseMode(entry.mode)) } }
                        )
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Noise control")

            if noise.mode == .ambient {
                ambientControls
            }
        }
    }

    @ViewBuilder
    private var ambientControls: some View {
        if let auto = noise.autoAmbient {
            Toggle(isOn: Binding(get: { auto }, set: { send(.setAutoAmbient($0)) })) {
                Text("Auto ambient sound")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        // With auto ambient sound on, the headset picks the level itself.
        CommitSlider(
            label: "Ambient level",
            value: noise.ambientLevel,
            range: noise.ambientRange,
            onCommit: { send(.setAmbientLevel($0)) }
        )
        .disabled(noise.autoAmbient == true)
    }
}

/// One choice among a few: a round glass button with its name underneath.
struct ModeButton: View {
    let title: String
    let symbol: String
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .frame(width: 44, height: 44)
                    .glassEffect(
                        isSelected ? .regular.tint(.accentColor).interactive() : .regular.interactive(),
                        in: .circle)
                    // The keyboard focus ring follows the round button
                    // instead of boxing the button and its caption.
                    .overlay {
                        if isFocused {
                            Circle().strokeBorder(Color.accentColor.opacity(0.8), lineWidth: 2.5).padding(-3)
                        }
                    }
                Text(title)
                    .font(.caption)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($isFocused)
        .focusEffectDisabled()
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A horizontal slider over whole numbers that shows its value while it is
/// dragged and reports it once, when released.
struct CommitSlider: View {
    let label: String
    let value: Int
    let range: ClosedRange<Int>
    let onCommit: (Int) -> Void

    @State private var draft: Double?

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
            if range.lowerBound < range.upperBound {
                Slider(
                    value: Binding(get: { draft ?? Double(value) }, set: { draft = $0.rounded() }),
                    in: Double(range.lowerBound)...Double(range.upperBound),
                    onEditingChanged: { isEditing in
                        guard !isEditing, let released = draft else { return }
                        draft = nil
                        if Int(released) != value { onCommit(Int(released)) }
                    }
                )
                .accessibilityLabel(label)
            } else {
                Spacer()
            }
            Text("\(Int(draft ?? Double(value)))")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(minWidth: 20, alignment: .trailing)
        }
    }
}
