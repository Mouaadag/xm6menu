import CoreBluetooth
import Foundation
import IOBluetooth

/// Receives the system's Bluetooth and power callbacks and hands them over to
/// the main thread, in order.
///
/// IOBluetooth delivers connect and disconnect notifications on a private
/// queue, not on the main thread, so nothing in here may assume main-thread
/// isolation: each entry point only copies the device address and forwards.
final class BluetoothCallbackRelay: NSObject, Sendable {
    enum Callback: Sendable, Equatable {
        case connected(address: String?)
        case disconnected(address: String?)
        case linkOpenFinished(address: String?, succeeded: Bool)
        case authorizationChanged
        case willSleep
        case didWake
    }

    private let deliver: @MainActor @Sendable (Callback) -> Void

    init(deliver: @escaping @MainActor @Sendable (Callback) -> Void) {
        self.deliver = deliver
    }

    @objc func deviceConnected(_ notification: IOBluetoothUserNotification?, device: IOBluetoothDevice?) {
        forward(.connected(address: device?.addressString))
    }

    @objc func deviceDisconnected(_ notification: IOBluetoothUserNotification?, device: IOBluetoothDevice?) {
        forward(.disconnected(address: device?.addressString))
    }

    /// Completion of `IOBluetoothDevice.openConnection(_:)`.
    @objc func connectionComplete(_ device: IOBluetoothDevice?, status: IOReturn) {
        forward(.linkOpenFinished(address: device?.addressString, succeeded: status == kIOReturnSuccess))
    }

    @objc func willSleep() { forward(.willSleep) }

    @objc func didWake() { forward(.didWake) }

    private func forward(_ callback: Callback) {
        let deliver = self.deliver
        DispatchQueue.main.async {
            MainActor.assumeIsolated { deliver(callback) }
        }
    }
}

extension BluetoothCallbackRelay: CBCentralManagerDelegate {
    /// Called once the user has answered the Bluetooth permission prompt.
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        forward(.authorizationChanged)
    }
}
