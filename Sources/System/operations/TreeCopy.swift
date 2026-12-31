import Darwin
import Foundation

/// Copies one file or folder with everything macOS stores about it.
struct TreeCopy {
    /// Called with the bytes copied so far.
    let report: (Int64) -> Void
    let isStopped: () -> Bool

    /// Instant on one drive, where macOS shares the data between both copies until one changes.
    func copy(_ source: URL, to target: URL) throws(DiskError) {
        if attempt(source, target, clones: true) == nil { return }
        DiskCalls.discard(target)
        guard !isStopped() else { throw DiskError(code: ECANCELED) }
        // Folders without write permission cannot be cloned, only copied.
        if let code = attempt(source, target, clones: false) {
            DiskCalls.discard(target)
            throw DiskError(code: isStopped() ? ECANCELED : code)
        }
    }

    /// Returns nil on success. The error number is only set when macOS gives one, so the result decides.
    private func attempt(_ source: URL, _ target: URL, clones: Bool) -> Int32? {
        let watch = Watch(report: report, isStopped: isStopped)
        return withExtendedLifetime(watch) {
            let state = copyfile_state_alloc()
            defer { copyfile_state_free(state) }
            copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CB), unsafeBitCast(Self.callback, to: UnsafeRawPointer.self))
            copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CTX), Unmanaged.passUnretained(watch).toOpaque())
            let flags = COPYFILE_ALL | COPYFILE_RECURSIVE | COPYFILE_NOFOLLOW | (clones ? COPYFILE_CLONE : 0)
            errno = 0
            let result = copyfile(source.path, target.path, state, copyfile_flags_t(flags))
            let code = errno
            guard result != 0 || watch.error != nil else { return nil }
            return watch.error ?? (code == 0 ? EIO : code)
        }
    }

    private final class Watch {
        let report: (Int64) -> Void
        let isStopped: () -> Bool
        var finished: Int64 = 0
        var error: Int32?

        init(report: @escaping (Int64) -> Void, isStopped: @escaping () -> Bool) {
            self.report = report
            self.isStopped = isStopped
        }
    }

    private static let callback: copyfile_callback_t = { what, stage, state, source, _, context in
        let code = errno
        guard let context else { return COPYFILE_QUIT }
        let watch = Unmanaged<Watch>.fromOpaque(context).takeUnretainedValue()
        if what == COPYFILE_RECURSE_ERROR || stage == COPYFILE_ERR {
            watch.error = code == 0 ? EIO : code
            return COPYFILE_QUIT
        }
        if what == COPYFILE_COPY_DATA, stage == COPYFILE_PROGRESS {
            var copied: off_t = 0
            copyfile_state_get(state, UInt32(COPYFILE_STATE_COPIED), &copied)
            watch.report(watch.finished + copied)
        } else if what == COPYFILE_RECURSE_FILE, stage == COPYFILE_FINISH, let source {
            var info = stat()
            if lstat(source, &info) == 0 { watch.finished += Int64(info.st_size) }
            watch.report(watch.finished)
        }
        return watch.isStopped() ? COPYFILE_QUIT : COPYFILE_CONTINUE
    }
}
