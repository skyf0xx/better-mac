import AppKit
import DeskCore

extension AppWindow {
    private typealias ProcessForPID = @convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus
    private typealias SetFront = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32) -> CGError
    private typealias PostEvent = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>) -> CGError

    private static let processForPID = PrivateSymbol.find("GetProcessForPID", as: ProcessForPID.self)
    private static let setFront = PrivateSymbol.find("_SLPSSetFrontProcessWithOptions", as: SetFront.self)
    private static let postEvent = PrivateSymbol.find("SLPSPostEventRecordTo", as: PostEvent.self)
    private static let userGenerated: UInt32 = 0x200

    /// Brings this one window forward, switching Space if needed.
    public func focus() {
        if app?.isHidden == true { app?.unhide() }
        if isMinimised { setMinimised(false) }
        var process = ProcessSerialNumber()
        if let processForPID = Self.processForPID, let setFront = Self.setFront, processForPID(pid, &process) == noErr,
           setFront(&process, id.number, Self.userGenerated) == .success {
            makeKey(&process)
        } else {
            app?.activate()
        }
        AXUIElementPerformAction(element.raw, kAXRaiseAction as CFString)
    }

    public var isMinimised: Bool { element.value(kAXMinimizedAttribute) ?? false }

    public func setMinimised(_ minimised: Bool) {
        element.set(kAXMinimizedAttribute, to: minimised ? kCFBooleanTrue : kCFBooleanFalse)
    }

    /// Sends the pair of window-server records that a click on the window would.
    private func makeKey(_ process: inout ProcessSerialNumber) {
        guard let postEvent = Self.postEvent else { return }
        var record = [UInt8](repeating: 0, count: 0xf8)
        record[0x04] = 0xf8
        record[0x3a] = 0x10
        for index in 0x20..<0x30 { record[index] = 0xff }
        withUnsafeBytes(of: id.number) { bytes in
            for (offset, byte) in bytes.enumerated() { record[0x3c + offset] = byte }
        }
        for phase in [UInt8(1), 2] {
            record[0x08] = phase
            _ = postEvent(&process, &record)
        }
    }
}
