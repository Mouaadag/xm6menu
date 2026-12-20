import Foundation
import Testing
@testable import MDRBridge

/// Collects what the relay delivers and on which thread.
@MainActor
private final class Recorder {
    var received: [BluetoothCallbackRelay.Callback] = []
    var allOnMainThread = true
}

// IOBluetooth calls back on a private queue. The app crashed at launch when
// the handler assumed the main thread.
@MainActor @Test func callbacksFromABackgroundThreadAreDeliveredOnTheMainThreadInOrder() async {
    let recorder = Recorder()
    let relay = BluetoothCallbackRelay { callback in
        recorder.allOnMainThread = recorder.allOnMainThread && Thread.isMainThread
        recorder.received.append(callback)
    }

    await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
        DispatchQueue.global().async {
            relay.deviceConnected(nil, device: nil)
            relay.deviceDisconnected(nil, device: nil)
            relay.connectionComplete(nil, status: kIOReturnSuccess)
            relay.connectionComplete(nil, status: kIOReturnError)
            relay.willSleep()
            relay.didWake()
            DispatchQueue.main.async { done.resume() }
        }
    }

    #expect(recorder.allOnMainThread)
    #expect(recorder.received == [
        .connected(address: nil),
        .disconnected(address: nil),
        .linkOpenFinished(address: nil, succeeded: true),
        .linkOpenFinished(address: nil, succeeded: false),
        .willSleep,
        .didWake,
    ])
}
