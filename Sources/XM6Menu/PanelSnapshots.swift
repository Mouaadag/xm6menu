import AppKit
import HeadphoneKit
import SwiftUI

/// Development aid: `XM6Menu --snapshots <directory>` renders the panel in a
/// few typical situations to PNG files, without any headset or Bluetooth.
@MainActor
enum PanelSnapshots {
    /// Measure the installed app with its actual headset. Do not send any
    /// settings or log Bluetooth addresses or the names of paired devices.
    static func checkLive(_ store: HeadphoneStore) {
        Task { @MainActor in
            let host = NSHostingController(rootView: PanelView(store: store))
            for second in 0...45 {
                if second > 0 { try? await Task.sleep(for: .seconds(1)) }
                guard let state = store.state, store.link == .connected else {
                    if second.isMultiple(of: 5) { print("Live \(second)s: \(store.statusText ?? "waiting")") }
                    fflush(stdout)
                    continue
                }
                let size = host.sizeThatFits(in: CGSize(width: PanelView.width, height: 0))
                print("Live \(second)s: \(state.modelName), battery \(state.batteryPercent ?? -1)%, "
                    + "noise \(String(describing: state.noise?.mode)), listening \(String(describing: state.listening?.mode)), "
                    + "EQ bands \(state.equalizer?.bands.count ?? 0), devices \(state.devices?.count ?? 0), "
                    + "priority \(String(describing: state.connection?.priority)), minimum \(size)")
                fflush(stdout)
                return
            }
        }
    }

    static func write(to directory: String) {
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        // The menu bar icon in both states, on a light and a dark strip.
        for dimmed in [false, true] {
            let icon = menuBarIcon(dimmed: dimmed)
            let strip = NSImage(size: NSSize(width: 80, height: 24), flipped: false) { rect in
                NSColor.white.setFill()
                NSRect(x: 0, y: 0, width: 40, height: 24).fill()
                NSColor.black.setFill()
                NSRect(x: 40, y: 0, width: 40, height: 24).fill()
                for (x, color) in [(CGFloat(12), NSColor.black), (CGFloat(52), NSColor.white)] {
                    let tinted = NSImage(size: icon.size, flipped: false) { iconRect in
                        icon.draw(in: iconRect)
                        color.set()
                        iconRect.fill(using: .sourceIn)
                        return true
                    }
                    tinted.draw(in: NSRect(x: x, y: 4, width: icon.size.width, height: icon.size.height))
                }
                _ = rect
                return true
            }
            if let tiff = strip.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) {
                let file = folder.appendingPathComponent(dimmed ? "menu-icon-dimmed.png" : "menu-icon.png")
                try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
            }
        }

        for scenario in scenarios {
            let store = HeadphoneStore(controller: PreviewController(steps: scenario.steps))
            store.start()
            let host = NSHostingView(
                rootView: PanelView(store: store).background(Color(nsColor: .windowBackgroundColor)))
            host.appearance = NSAppearance(named: scenario.dark ? .darkAqua : .aqua)
            host.frame = NSRect(origin: .zero, size: host.fittingSize)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = host.appearance
            window.contentView = host
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            host.frame = NSRect(origin: .zero, size: host.fittingSize)
            window.setContentSize(host.frame.size)
            window.layoutIfNeeded()

            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let file = folder.appendingPathComponent("\(scenario.name).png")
            try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
        }
    }

    /// Development aid: `XM6Menu --preview <scenario> [--dark]` shows one
    /// scenario in a real window, over the same kind of translucent backdrop
    /// as the menu bar panel. Liquid Glass is drawn by the window server, so
    /// it only shows in a window that is really on screen: the PNG renders
    /// above leave glass areas blank. Prints the window number, for
    /// `screencapture -l`.
    static func showPreview(named name: String, dark: Bool, saveTo file: String? = nil) {
        guard let scenario = scenarios.first(where: { $0.name == name }) else {
            print("Unknown scenario. Known: \(scenarios.map(\.name).joined(separator: ", "))")
            return
        }
        let application = NSApplication.shared
        // A regular application, so that screen tools can find the window.
        application.setActivationPolicy(.regular)
        let store = HeadphoneStore(controller: PreviewController(steps: scenario.steps))
        store.start()

        let backdrop = NSVisualEffectView()
        backdrop.material = .popover
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        let host = NSHostingView(rootView: PanelView(store: store))
        host.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor),
            host.topAnchor.constraint(equalTo: backdrop.topAnchor),
            host.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor),
        ])

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: PanelView.width, height: 400),
            styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = backdrop
        window.setContentSize(host.fittingSize)
        window.center()
        window.level = .floating
        var backing: NSWindow?
        if file != nil {
            // The menu bar panel has no title bar: no buttons, no empty strip.
            host.safeAreaRegions = []
            for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                window.standardWindowButton(button)?.isHidden = true
            }
            window.setContentSize(host.fittingSize)
            window.center()
            // The panel is translucent: a plain window behind it keeps
            // whatever is on the desktop out of the picture.
            let plain = NSWindow(
                contentRect: window.frame.insetBy(dx: -60, dy: -60), styleMask: [.borderless],
                backing: .buffered, defer: false)
            plain.backgroundColor = NSColor(white: dark ? 0.16 : 0.9, alpha: 1)
            plain.level = .floating
            plain.orderFront(nil)
            backing = plain
        }
        window.makeKeyAndOrderFront(nil)
        application.activate(ignoringOtherApps: true)
        print("window \(window.windowNumber)")
        fflush(stdout)
        if let file {
            // No keyboard focus ring in the picture.
            window.makeFirstResponder(nil)
            // Leave the window server time to draw the glass effects.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                let saved = save(window, to: file)
                print(saved ? "saved \(file)" : "could not save \(file)")
                backing?.close()
                exit(saved ? 0 : 1)
            }
        }
        application.run()
    }

    /// Saves a picture of one of the app's own windows as the screen shows
    /// it, glass effects included. ScreenCaptureKit would need the Screen
    /// Recording permission; the older call does not for the app's own
    /// windows, and current SDKs only leave it reachable by name.
    private static func save(_ window: NSWindow, to file: String) -> Bool {
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImage") else { return false }
        let capture = unsafeBitCast(symbol, to: Capture.self)
        let onlyThisWindow: UInt32 = 1 << 3
        let withoutShadowAtFullResolution: UInt32 = (1 << 0) | (1 << 3)
        guard
            let image = capture(.null, onlyThisWindow, UInt32(window.windowNumber), withoutShadowAtFullResolution)?
                .takeRetainedValue(),
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { return false }
        return (try? data.write(to: URL(fileURLWithPath: file))) != nil
    }

    /// Development aid: `XM6Menu --check-layout` measures the width each
    /// section asks for when nothing constrains it. A control whose natural
    /// width exceeds the panel does not always shrink in the real menu bar
    /// window: it then pushes the whole content out of the panel. Also check
    /// that long panels fit small displays without collapsing the settings.
    static func checkLayout() -> Int {
        _ = NSApplication.shared
        let available = PanelView.width - 2 * PanelView.padding
        let send: (HeadphoneIntent) -> Void = { _ in }
        let store = HeadphoneStore(controller: PreviewController(steps: [(.connected, sample)]))
        store.start()

        var sections: [(name: String, view: AnyView)] = [("footer", AnyView(FooterSection(store: store)))]
        for (suffix, state) in [("", sample), ("-ambient", ambientSample)] {
            if let noise = state.noise {
                sections.append(("noise" + suffix, AnyView(NoiseSection(noise: noise, send: send))))
            }
            if let listening = state.listening {
                sections.append(("listening" + suffix, AnyView(ListeningSection(listening: listening, send: send))))
            }
            if let equalizer = state.equalizer {
                sections.append(("equalizer" + suffix, AnyView(EqualizerSection(equalizer: equalizer, send: send))))
            }
            if let devices = state.devices {
                sections.append(("devices" + suffix, AnyView(DevicesSection(devices: devices, send: send))))
            }
            if let connection = state.connection {
                sections.append(("connection" + suffix, AnyView(ConnectionSection(connection: connection, send: send))))
            }
        }

        var problems = 0
        for dimmed in [false, true] {
            let coverage = inkCoverage(of: menuBarIcon(dimmed: dimmed))
            let fits = coverage >= 0.7
            if !fits { problems += 1 }
            print("\(fits ? "ok  " : "SMALL") menu bar icon\(dimmed ? " (dimmed)" : ""): drawing spans \(Int(coverage * 100))% of its width")
        }
        for section in sections {
            let width = NSHostingView(rootView: section.view.fixedSize()).fittingSize.width
            let fits = width <= available
            if !fits { problems += 1 }
            print("\(fits ? "ok  " : "WIDE") \(section.name): asks for \(Int(width.rounded(.up))) pt of \(Int(available)) pt")
        }
        let crowded = HeadphoneStore(controller: PreviewController(steps: [(.connected, crowdedSample)]))
        crowded.start()
        let naturalHeight = NSHostingView(rootView: PanelView(store: crowded, heightLimit: 2000)).fittingSize.height
        for limit: CGFloat in [560, 700, 900, 1200] {
            let panel = NSHostingView(rootView: PanelView(store: crowded, heightLimit: limit))
            let size = panel.fittingSize
            let fits = size.width == PanelView.width && size.height <= limit
                && abs(size.height - min(limit, naturalHeight)) <= 1
            if !fits { problems += 1 }
            print("\(fits ? "ok  " : "FAIL") 8 devices and alert: \(size.height) pt for a \(Int(limit)) pt limit")
        }
        // MenuBarExtra can propose zero height, or reuse the small height of
        // the connecting panel. fittingSize alone misses both cases.
        for (name, source) in [("connected", store), ("crowded", crowded)] {
            for limit: CGFloat in [560, 1100] {
                let host = NSHostingController(rootView: PanelView(store: source, heightLimit: limit))
                let ideal = host.sizeThatFits(in: CGSize(width: PanelView.width, height: limit))
                for proposal: CGFloat in [0, 157] {
                    let size = host.sizeThatFits(in: CGSize(width: PanelView.width, height: proposal))
                    let fits = size.width == PanelView.width && size.height >= 540 && size.height <= limit
                        && abs(size.height - ideal.height) < 1
                    if !fits { problems += 1 }
                    print("\(fits ? "ok  " : "FAIL") \(name) proposed \(Int(proposal)) pt, measured \(Int(size.height)) pt (limit \(Int(limit)))")
                }
            }
        }
        return problems
    }

    /// The share of the image's width that actually carries ink. A symbol
    /// drawn at the wrong scale leaves most of its image empty.
    private static func inkCoverage(of image: NSImage) -> Double {
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
            bitmap.pixelsWide > 0
        else { return 0 }
        var minX = bitmap.pixelsWide
        var maxX = -1
        for x in 0..<bitmap.pixelsWide {
            for y in 0..<bitmap.pixelsHigh where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.05 {
                minX = min(minX, x)
                maxX = max(maxX, x)
                break
            }
        }
        guard maxX >= minX else { return 0 }
        return Double(maxX - minX + 1) / Double(bitmap.pixelsWide)
    }

    private struct Scenario {
        var name: String
        var dark = false
        var steps: [(LinkState, HeadphoneState?)]
    }

    private static var ambientSample: HeadphoneState {
        var ambient = sample
        ambient.noise?.mode = .ambient
        ambient.noise?.autoAmbient = false
        ambient.noise?.ambientLevel = 12
        ambient.equalizer?.presetID = 24
        ambient.equalizer?.isAdjustable = true
        ambient.equalizer?.bands = [3, 2, 0, -1, -2, 0, 1, 2, 4, 5]
        return ambient
    }

    private static var crowdedSample: HeadphoneState {
        var state = ambientSample
        for index in 4...8 {
            state.devices?.append(PairedDevice(
                id: "AA:AA:AA:AA:AA:0\(index)", name: "Device \(index)",
                isConnected: false, isPlaybackDevice: false, isThisMac: false))
        }
        state.pendingAlert = "The headphones will disconnect briefly to apply this change. Continue?"
        return state
    }

    private static var scenarios: [Scenario] {
        let ambient = ambientSample
        var alert = sample
        alert.pendingAlert = "The headphones will disconnect briefly to apply this change. Continue?"
        return [
            Scenario(name: "connected", steps: [(.connected, sample)]),
            Scenario(name: "connected-dark", dark: true, steps: [(.connected, sample)]),
            Scenario(name: "ambient-custom-eq", steps: [(.connected, ambient)]),
            Scenario(name: "alert", steps: [(.connected, alert)]),
            Scenario(name: "crowded", steps: [(.connected, crowdedSample)]),
            Scenario(name: "choose-headset", steps: [(.chooseHeadset([
                HeadsetChoice(id: "AA:BB:CC:DD:EE:FF", name: "Studio headphones")
            ]), nil)]),
            Scenario(name: "yielded", steps: [(.connected, sample), (.yielded, nil)]),
            Scenario(name: "reconnecting", steps: [(.connected, sample), (.yielded, nil), (.connecting, nil)]),
            Scenario(name: "not-connected", steps: [(.notConnectedToThisMac(reason: nil), nil)]),
            Scenario(name: "not-reachable", steps: [
                (.notConnectedToThisMac(reason: "Headphones not reachable. Are they switched on?"), nil)
            ]),
            Scenario(name: "bluetooth-denied", steps: [(.bluetoothDenied, nil)]),
            Scenario(name: "failed", steps: [(.failed("Timed out initializing the headphones"), nil)]),
        ]
    }

    private static var sample: HeadphoneState {
        HeadphoneState(
            modelName: "WH-1000XM6",
            batteryPercent: 43,
            isCharging: false,
            noise: NoiseControl(mode: .cancelling, ambientLevel: 20, ambientRange: 1...20, autoAmbient: true),
            listening: Listening(
                mode: .standard,
                options: [
                    ListeningOption(mode: .standard, isAvailable: true),
                    ListeningOption(mode: .backgroundMusic, isAvailable: true),
                    ListeningOption(mode: .cinema, isAvailable: false),
                ]
            ),
            equalizer: Equalizer(
                presetID: 17,
                presets: [
                    EQPreset(id: 0, name: "Off"), EQPreset(id: 16, name: "Heavy"), EQPreset(id: 17, name: "Clear"),
                    EQPreset(id: 18, name: "Hard"), EQPreset(id: 19, name: "Soft"), EQPreset(id: 20, name: "Gaming"),
                    EQPreset(id: 24, name: "Custom"), EQPreset(id: 25, name: "User 1"), EQPreset(id: 26, name: "User 2"),
                ],
                bands: [0, 0, 0, 0, 0, 0, 0, 2, 2, 3],
                bandFrequenciesHz: [31, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000],
                bandRange: -6...6,
                isAdjustable: false
            ),
            devices: [
                PairedDevice(id: "AA:AA:AA:AA:AA:01", name: "MacBook Pro", isConnected: true, isPlaybackDevice: false, isThisMac: true),
                PairedDevice(id: "AA:AA:AA:AA:AA:02", name: "iPhone", isConnected: true, isPlaybackDevice: true, isThisMac: false),
                PairedDevice(id: "AA:AA:AA:AA:AA:03", name: "Living room TV", isConnected: false, isPlaybackDevice: false, isThisMac: false),
            ],
            connection: ConnectionSetting(priority: .soundQuality),
            canPowerOff: true,
            pendingAlert: nil
        )
    }
}

/// Replays a fixed list of reports instead of talking to a headset.
@MainActor
private final class PreviewController: HeadphoneControlling {
    var onChange: (@MainActor (LinkState, HeadphoneState?) -> Void)?
    private let steps: [(LinkState, HeadphoneState?)]

    init(steps: [(LinkState, HeadphoneState?)]) {
        self.steps = steps
    }

    func start() {
        for (link, state) in steps { onChange?(link, state) }
    }

    func send(_ intent: HeadphoneIntent) {}
    func panelDidOpen() {}
}
