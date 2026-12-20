import HeadphoneKit
import SwiftUI

struct EqualizerSection: View {
    let equalizer: Equalizer
    let send: (HeadphoneIntent) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingRow(title: "Equalizer") {
                Picker("Equalizer preset", selection: presetBinding) {
                    ForEach(equalizer.presets, id: \.id) { preset in
                        Text(preset.name).tag(UInt32?.some(preset.id))
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
            }

            if !equalizer.bands.isEmpty {
                bands
                    .disabled(!equalizer.isAdjustable)
                    .padding(.horizontal, 6)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    /// nil when the headset is on a preset it did not list: nothing is selected.
    private var presetBinding: Binding<UInt32?> {
        Binding(
            get: { equalizer.presets.contains { $0.id == equalizer.presetID } ? equalizer.presetID : nil },
            set: { if let id = $0, id != equalizer.presetID { send(.setEqualizerPreset(id)) } }
        )
    }

    private var bands: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(equalizer.bands.enumerated()), id: \.offset) { index, value in
                let frequency = index < equalizer.bandFrequenciesHz.count ? equalizer.bandFrequenciesHz[index] : 0
                VStack(spacing: 4) {
                    VerticalSlider(
                        value: value,
                        range: equalizer.bandRange,
                        label: "\(frequency) hertz",
                        onCommit: { newValue in
                            var all = equalizer.bands
                            all[index] = newValue
                            send(.setEqualizerBands(all))
                        }
                    )
                    .frame(height: 84)
                    Text(formatFrequency(frequency))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// A vertical slider over whole numbers. It follows the pointer while dragged
/// and reports its value once, when released.
struct VerticalSlider: View {
    let value: Int
    let range: ClosedRange<Int>
    let label: String
    let onCommit: (Int) -> Void

    @State private var draft: Int?
    @Environment(\.isEnabled) private var isEnabled

    private static let thumb: CGFloat = 12

    var body: some View {
        GeometryReader { geometry in
            let travel = max(geometry.size.height - Self.thumb, 1)
            let shown = draft ?? value
            let y = travel * (1 - fraction(of: shown)) + Self.thumb / 2
            let middle = travel * (1 - fraction(of: clamped(0))) + Self.thumb / 2

            ZStack {
                Capsule()
                    .fill(.tertiary)
                    .frame(width: 4)
                // Filled from the zero line to the thumb.
                Capsule()
                    .fill(isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .frame(width: 4, height: abs(y - middle))
                    .position(x: geometry.size.width / 2, y: (y + middle) / 2)
                Circle()
                    .fill(isEnabled ? Color.white : Color(white: 0.85))
                    .shadow(color: .black.opacity(0.3), radius: 1, y: 0.5)
                    .frame(width: Self.thumb, height: Self.thumb)
                    .position(x: geometry.size.width / 2, y: y)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let position = 1 - (drag.location.y - Self.thumb / 2) / travel
                        draft = level(at: position)
                    }
                    .onEnded { _ in
                        guard let released = draft else { return }
                        draft = nil
                        if released != value { onCommit(released) }
                    }
            )
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(draft ?? value)")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 1 : -1
            let next = clamped(value + step)
            if next != value { onCommit(next) }
        }
    }

    private func clamped(_ level: Int) -> Int {
        min(max(level, range.lowerBound), range.upperBound)
    }

    private func fraction(of level: Int) -> CGFloat {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0.5 }
        return CGFloat(clamped(level) - range.lowerBound) / CGFloat(span)
    }

    private func level(at fraction: CGFloat) -> Int {
        let span = CGFloat(range.upperBound - range.lowerBound)
        return clamped(range.lowerBound + Int((min(max(fraction, 0), 1) * span).rounded()))
    }
}
