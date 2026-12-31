import CoreGraphics

@MainActor
public enum CommandKey {
    public static var isHeld: Bool {
        CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand)
    }
}
