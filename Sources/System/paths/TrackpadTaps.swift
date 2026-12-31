import AppKit
import DeskCore
import Synchronization

public enum TrackpadError: Error {
    /// macOS no longer offers the private functions this needs.
    case unavailable
}

/// Reports three-finger taps on any trackpad, for which macOS has no public call.
@MainActor
public final class TrackpadTaps {
    private let onTap: @MainActor () -> Void
    private var devices: [AnyObject] = []
    private var wakeObserver: (any NSObjectProtocol)?

    public init(onTap: @escaping @MainActor () -> Void) {
        self.onTap = onTap
    }

    public func start() throws(TrackpadError) {
        guard let functions = MultitouchFunctions.shared else { throw .unavailable }
        listener.withLock { $0 = Listener(onTap: onTap) }
        listen(functions)
        // The trackpad can stop reporting after sleep.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.release(functions)
                self?.listen(functions)
            }
        }
    }

    public func stop() {
        wakeObserver.map(NSWorkspace.shared.notificationCenter.removeObserver)
        wakeObserver = nil
        listener.withLock { $0 = nil }
        if let functions = MultitouchFunctions.shared { release(functions) }
    }

    private func listen(_ functions: MultitouchFunctions) {
        devices = functions.devices()?.takeRetainedValue() as [AnyObject]? ?? []
        for device in devices {
            functions.register(device, receiveFrame)
            _ = functions.start(device, 0)
        }
    }

    private func release(_ functions: MultitouchFunctions) {
        for device in devices {
            functions.unregister(device, receiveFrame)
            _ = functions.stop(device)
        }
        devices = []
    }
}

/// The framework calls back on its own thread and carries no context, so the listener is global.
/// Only a finished tap reaches the main thread.
private struct Listener {
    let onTap: @MainActor () -> Void
    var taps: [Int: ThreeFingerTap] = [:]
}

private let listener = Mutex<Listener?>(nil)

private func receiveFrame(
    _ device: UnsafeRawPointer?, _ records: UnsafeRawPointer?, _ count: Int32, _ time: Double, _ frame: Int32
) -> Int32 {
    let touches = TouchFrame.touches(records, count: Int(count))
    let onTap: (@MainActor () -> Void)? = listener.withLock {
        let key = Int(bitPattern: device)
        return $0?.taps[key, default: ThreeFingerTap()].add(touches, at: time) == true ? $0?.onTap : nil
    }
    if let onTap { Task { @MainActor in onTap() } }
    return 0
}

private struct MultitouchFunctions: Sendable {
    typealias Frame = @convention(c) (UnsafeRawPointer?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32

    static let shared = MultitouchFunctions()

    let devices: @convention(c) () -> Unmanaged<CFArray>?
    let register: @convention(c) (AnyObject, Frame) -> Void
    let unregister: @convention(c) (AnyObject, Frame) -> Void
    let start: @convention(c) (AnyObject, Int32) -> Int32
    let stop: @convention(c) (AnyObject) -> Int32

    private init?() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let library = dlopen(path, RTLD_LAZY), let devices = dlsym(library, "MTDeviceCreateList"),
              let register = dlsym(library, "MTRegisterContactFrameCallback"),
              let unregister = dlsym(library, "MTUnregisterContactFrameCallback"),
              let start = dlsym(library, "MTDeviceStart"), let stop = dlsym(library, "MTDeviceStop")
        else { return nil }
        self.devices = unsafeBitCast(devices, to: (@convention(c) () -> Unmanaged<CFArray>?).self)
        self.register = unsafeBitCast(register, to: (@convention(c) (AnyObject, Frame) -> Void).self)
        self.unregister = unsafeBitCast(unregister, to: (@convention(c) (AnyObject, Frame) -> Void).self)
        self.start = unsafeBitCast(start, to: (@convention(c) (AnyObject, Int32) -> Int32).self)
        self.stop = unsafeBitCast(stop, to: (@convention(c) (AnyObject) -> Int32).self)
    }
}
