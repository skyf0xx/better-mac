import Darwin
import Foundation

final class Watch {
    var calls = 0
    var quitAfter = Int.max
    var errors: [Int32] = []
    var finishedFiles = 0
}
let callback: copyfile_callback_t = { what, stage, state, _, _, context in
    let watch = Unmanaged<Watch>.fromOpaque(context!).takeUnretainedValue()
    watch.calls += 1
    if what == COPYFILE_RECURSE_ERROR || stage == COPYFILE_ERR {
        watch.errors.append(errno)
        return COPYFILE_QUIT
    }
    if what == COPYFILE_RECURSE_FILE, stage == COPYFILE_FINISH { watch.finishedFiles += 1 }
    return watch.calls > watch.quitAfter ? COPYFILE_QUIT : COPYFILE_CONTINUE
}

/// Checks the macOS file calls that Explorer's operations rely on. Works only in a temporary folder and two small disk images.
@MainActor
@main
struct Probe {
    static var failures = 0
    static func check(_ passed: Bool, _ what: String) {
        print(passed ? "ok  " : "FAIL", what)
        if !passed { failures += 1 }
    }
    static func note(_ text: String) { print("note", text) }

    static let files = FileManager.default
    static let root = files.temporaryDirectory.appending(path: "operations-probe-\(UUID().uuidString)", directoryHint: .isDirectory)

    static func path(_ name: String) -> String { root.appending(path: name).path }
    static func write(_ name: String, _ text: String = "x") { files.createFile(atPath: path(name), contents: Data(text.utf8)) }
    static func text(_ name: String) -> String? { files.contents(atPath: path(name)).map { String(decoding: $0, as: UTF8.self) } }
    static func rename(_ a: String, _ b: String, _ flags: Int32) -> Int32 { renamex_np(a, b, UInt32(flags)) == 0 ? 0 : errno }
    @discardableResult
    static func tool(_ name: String, _ arguments: String...) -> Int32 {
        let process = Process()
        process.executableURL = URL(filePath: name)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    static func copy(_ from: String, _ to: String, _ watch: Watch, clone: Bool) -> Int32 {
        let state = copyfile_state_alloc()
        defer { copyfile_state_free(state) }
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CB), unsafeBitCast(callback, to: UnsafeRawPointer.self))
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CTX), Unmanaged.passUnretained(watch).toOpaque())
        let flags = COPYFILE_ALL | COPYFILE_RECURSIVE | COPYFILE_NOFOLLOW | (clone ? COPYFILE_CLONE : 0)
        let result = copyfile(from, to, state, copyfile_flags_t(flags))
        return result
    }

    static func main() throws {
        try files.createDirectory(at: root, withIntermediateDirectories: true)

        // Renaming without overwriting
        write("a", "first"); write("b", "second")
        check(rename(path("a"), path("b"), RENAME_EXCL) == EEXIST && text("b") == "second", "an exclusive rename refuses to overwrite")
        write("case.txt")
        note("exclusive rename that only changes case returns \(rename(path("case.txt"), path("CASE.txt"), RENAME_EXCL))")
        check(Darwin.rename(path("case.txt"), path("Case.txt")) == 0, "a plain rename changes case")

        // Copying a tree
        try files.createDirectory(atPath: path("tree/sub"), withIntermediateDirectories: true)
        for index in 0..<200 { write("tree/sub/\(index)", "content") }
        try files.createSymbolicLink(atPath: path("tree/link"), withDestinationPath: "/nowhere")
        for clone in [true, false] {
            let watch = Watch()
            let name = clone ? "cloned" : "copied"
            check(copy(path("tree"), path(name), watch, clone: clone) == 0, "a tree is \(name)")
            check((try? files.contentsOfDirectory(atPath: path("\(name)/sub")).count) == 200, "with every file")
            check((try? files.destinationOfSymbolicLink(atPath: path("\(name)/link"))) == "/nowhere", "and its links as links")
            note("\(name): \(watch.calls) callbacks, \(watch.finishedFiles) finished files")
        }
        let stopped = Watch(); stopped.quitAfter = 60
        check(copy(path("tree"), path("stopped"), stopped, clone: true) != 0, "a tree copy can be stopped")

        // An unreadable file inside
        chmod(path("tree/sub/7"), 0)
        let blocked = Watch()
        check(copy(path("tree"), path("blocked"), blocked, clone: false) != 0 && !blocked.errors.isEmpty, "an unreadable file fails the copy: \(blocked.errors)")
        chmod(path("tree/sub/7"), 0o644)

        // Folders and files that refuse changes
        chmod(path("tree/sub"), 0o555)
        check(copy(path("tree"), path("fixed clone"), Watch(), clone: true) != 0, "cloning a folder without write permission fails")
        check(copy(path("tree"), path("fixed"), Watch(), clone: false) == 0, "and copying it works")
        for name in ["fixed clone/sub", "fixed/sub"] { chmod(path(name), 0o755) }
        chmod(path("tree/sub"), 0o755)
        write("locked"); chflags(path("locked"), UInt32(UF_IMMUTABLE))
        let lockedCopy = copy(path("locked"), path("locked copy"), Watch(), clone: true)
        var info = stat(); lstat(path("locked copy"), &info)
        note("copying a locked file returns \(lockedCopy); the copy is \(info.st_flags & UInt32(UF_IMMUTABLE) != 0 ? "locked" : "unlocked")")
        check(rename(path("locked"), path("moved"), RENAME_EXCL) == EPERM, "a locked file cannot be renamed")
        chflags(path("locked"), 0); chflags(path("locked copy"), 0)

        // The Trash
        write("rubbish-\(root.lastPathComponent)")
        var trashed: NSURL?
        try files.trashItem(at: root.appending(path: "rubbish-\(root.lastPathComponent)"), resultingItemURL: &trashed)
        check(trashed.map { files.fileExists(atPath: $0.path!) } == true, "a trashed item reports where it went")
        if let trashed, trashed.lastPathComponent!.contains(root.lastPathComponent) { try files.removeItem(at: trashed as URL) }

        // Other drives
        for (kind, label) in [("HFS+", "OpsProbeA"), ("ExFAT", "OPSPROBEB")] {
            let image = path("\(label).dmg")
            let mount = path(label)
            tool("/usr/bin/hdiutil", "create", "-size", "8m", "-fs", kind, "-volname", label, "-quiet", image)
            tool("/usr/bin/hdiutil", "attach", "-nobrowse", "-quiet", "-mountpoint", mount, image)
            write("crossing")
            check(rename(path("crossing"), mount + "/crossing", RENAME_EXCL) == EXDEV, "\(kind): a rename to another drive says so")
            let copied = copy(path("crossing"), mount + "/part", Watch(), clone: true)
            check(copied == 0, "\(kind): the clone flag falls back to a copy (\(copied))")
            note("\(kind): exclusive rename returns \(rename(mount + "/part", mount + "/whole", RENAME_EXCL))")
            tool("/usr/bin/hdiutil", "detach", "-quiet", "-force", mount)
        }

        try? files.removeItem(at: root)
        print("failures:", failures)
        exit(failures == 0 ? 0 : 1)
    }
}
