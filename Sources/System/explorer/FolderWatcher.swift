import CoreServices
import Foundation

/// Reports changes to the items directly inside one folder until it is released.
@MainActor
public final class FolderWatcher {
    private static let latency = 0.2

    private var stream: FSEventStreamRef?
    private let path: String
    private let handler: () -> Void

    public init(_ folder: URL, handler: @escaping () -> Void) {
        self.handler = handler
        // Events name the real path, such as /private/tmp for /tmp.
        path = realpath(folder.path, nil).map { pointer in
            defer { free(pointer) }
            return String(cString: pointer)
        } ?? folder.path
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let flags = kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagWatchRoot | kFSEventStreamCreateFlagUseCFTypes
        stream = FSEventStreamCreate(
            nil, folderChanged, &context, [path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            Self.latency, FSEventStreamCreateFlags(flags)
        )
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    isolated deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }

    /// macOS also reports every folder below this one.
    fileprivate func received(_ paths: [String], mustRescan: Bool) {
        let isHere = paths.contains { $0 == path || $0 == path + "/" }
        if mustRescan || isHere { handler() }
    }
}

private func folderChanged(
    stream: ConstFSEventStreamRef, context: UnsafeMutableRawPointer?, count: Int, paths: UnsafeMutableRawPointer,
    flags: UnsafePointer<FSEventStreamEventFlags>, ids: UnsafePointer<FSEventStreamEventId>
) {
    guard let context else { return }
    let changed = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
    let rescan = FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)
    let mustRescan = (0..<count).contains { flags[$0] & rescan != 0 }
    nonisolated(unsafe) let owner = context
    MainActor.assumeIsolated {
        Unmanaged<FolderWatcher>.fromOpaque(owner).takeUnretainedValue().received(changed, mustRescan: mustRescan)
    }
}
