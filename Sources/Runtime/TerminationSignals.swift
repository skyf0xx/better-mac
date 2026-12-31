import AppKit

/// Turns SIGTERM and SIGINT into a normal quit, so features undo their system changes.
@MainActor
public final class TerminationSignals {
    private var sources: [any DispatchSourceSignal] = []

    public init() {
        for number in [SIGTERM, SIGINT] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
            source.resume()
            sources.append(source)
        }
    }
}
