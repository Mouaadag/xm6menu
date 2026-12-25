import AppKit
import HeadphoneKit
import MDRBridge
import SwiftUI

@main
enum Launcher {
    static func main() {
        // Development aid: render the panel to PNG files instead of running.
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--snapshots"), index + 1 < arguments.count {
            MainActor.assumeIsolated { PanelSnapshots.write(to: arguments[index + 1]) }
            exit(0)
        }
        if arguments.contains("--check-layout") {
            let problems = MainActor.assumeIsolated { PanelSnapshots.checkLayout() }
            exit(problems == 0 ? 0 : 1)
        }
        if let index = arguments.firstIndex(of: "--preview"), index + 1 < arguments.count {
            MainActor.assumeIsolated {
                var file: String?
                if let save = arguments.firstIndex(of: "--save"), save + 1 < arguments.count {
                    file = arguments[save + 1]
                }
                PanelSnapshots.showPreview(
                    named: arguments[index + 1], dark: arguments.contains("--dark"), saveTo: file)
            }
            exit(0)
        }

        // One copy at a time: the headset accepts a single control session,
        // and two copies would keep taking it from each other. The modes
        // above never talk to the headset, so they do not take the lock.
        let lock = InstanceLock.acquire(at: lockFile)
        if case .heldByAnother = lock {
            FileHandle.standardError.write(Data("XM6Menu is already running.\n".utf8))
            exit(0)
        }
        // If the lock file cannot be used at all, run anyway: refusing to
        // start would be worse than the rare double launch.
        withExtendedLifetime(lock) { XM6MenuApp.main() }
    }

    private static var lockFile: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support
            .appendingPathComponent("XM6Menu", isDirectory: true)
            .appendingPathComponent("instance.lock")
    }
}

struct XM6MenuApp: App {
    @State private var store: HeadphoneStore

    init() {
        let store = HeadphoneStore(controller: MDRHeadphoneController())
        store.start()
        if CommandLine.arguments.contains("--check-live") {
            PanelSnapshots.checkLive(store)
        }
        _store = State(initialValue: store)
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(store: store)
        } label: {
            Image(nsImage: menuBarIcon(dimmed: store.isUnreachable))
        }
        .menuBarExtraStyle(.window)
    }
}

/// The headphones symbol as a template image. Menu bar labels ignore
/// SwiftUI's opacity, so the dimmed variant is drawn with a lower alpha.
@MainActor
func menuBarIcon(dimmed: Bool) -> NSImage {
    let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
    guard let symbol = NSImage(systemSymbolName: "headphones", accessibilityDescription: "XM6Menu")?
        .withSymbolConfiguration(configuration)
    else { return NSImage() }
    // Drawn once into a bitmap, here on the main thread. A drawing handler
    // would be called back by AppKit on a thread of its choosing.
    let scale = 2
    let size = symbol.size
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size.width.rounded(.up)) * scale, pixelsHigh: Int(size.height.rounded(.up)) * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return symbol }
    // The size in points must be set before the context is created: the
    // context takes its scale from it. Set afterwards, the symbol is drawn
    // at half size in a corner of the bitmap.
    bitmap.size = size
    guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return symbol }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    symbol.draw(
        in: NSRect(origin: .zero, size: size), from: .zero, operation: .sourceOver,
        fraction: dimmed ? 0.4 : 1)
    NSGraphicsContext.restoreGraphicsState()

    let image = NSImage(size: size)
    image.addRepresentation(bitmap)
    image.isTemplate = true
    image.accessibilityDescription = dimmed ? "XM6Menu, headphones not reachable" : "XM6Menu"
    return image
}
