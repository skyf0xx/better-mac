import AppKit

extension NSRunningApplication {
    /// The identifier of the app's process. macOS reports none for apps that replace themselves while starting, such as
    /// Discord, so those are found by their program file.
    public var pid: pid_t? {
        if processIdentifier > 0 { return processIdentifier }
        return executableURL.flatMap { ProcessList.pid(running: $0.path) }
    }
}

enum ProcessList {
    private static let longestPath = 4 * Int(MAXPATHLEN)

    static func pid(running program: String) -> pid_t? { all().first { path(of: $0) == program } }

    static func isRunning(_ pid: pid_t) -> Bool { path(of: pid) != nil }

    private static func all() -> [pid_t] {
        // Room for processes that start between the two calls.
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        return Array(pids.prefix(max(Int(count), 0)))
    }

    static func path(of pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: longestPath)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil
    }
}
