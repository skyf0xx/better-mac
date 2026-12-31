import Foundation

/// Checks how the Mac's own `bsdtar` lists, extracts and refuses archives. Works only in a temporary folder.
@MainActor
@main
struct Probe {
    static var failures = 0
    static let files = FileManager.default
    static let root = files.temporaryDirectory.appending(path: "tools-probe-\(UUID().uuidString)", directoryHint: .isDirectory)

    static func check(_ passed: Bool, _ what: String) {
        print(passed ? "ok  " : "FAIL", what)
        if !passed { failures += 1 }
    }

    static func run(_ tool: String, _ arguments: [String], in folder: String = "") -> (status: Int32, out: String, error: String) {
        let process = Process(), out = root.appending(path: "out.log"), error = root.appending(path: "error.log")
        for log in [out, error] { files.createFile(atPath: log.path, contents: nil) }
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        process.currentDirectoryURL = root.appending(path: folder)
        // Without a UTF-8 locale, names outside ASCII cannot be converted.
        process.environment = ["LC_ALL": "en_US.UTF-8"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = try? FileHandle(forWritingTo: out)
        process.standardError = try? FileHandle(forWritingTo: error)
        try? process.run()
        process.waitUntilExit()
        func text(_ log: URL) -> String { files.contents(atPath: log.path).map { String(decoding: $0, as: UTF8.self) } ?? "" }
        return (process.terminationStatus, text(out), text(error))
    }

    static func tar(_ arguments: String..., in folder: String = "") -> (status: Int32, out: String, error: String) {
        run("/usr/bin/bsdtar", arguments, in: folder)
    }

    static func list(_ archive: String) -> (status: Int32, out: String, error: String) {
        tar("-cf", "-", "--format=mtree", "--options=!all,type,size,time", "@\(archive)")
    }

    static func fresh(_ name: String) throws { try files.createDirectory(at: root.appending(path: name), withIntermediateDirectories: true) }
    static func exists(_ name: String) -> Bool { files.fileExists(atPath: root.appending(path: name).path) }

    static func main() throws {
        defer { try? files.removeItem(at: root) }
        try fresh("src/sub")
        for name in ["src/a.txt", "src/sub/né w.txt", "src/odd [1]*?.txt", "src/other.txt"] {
            files.createFile(atPath: root.appending(path: name).path, contents: Data(name.utf8))
        }
        setxattr(root.appending(path: "src/a.txt").path, "com.test.tag", "v", 1, 0, 0)

        for (name, make) in [
            ("plain.zip", ["--format", "zip"]), ("a.7z", ["--format", "7zip"]), ("a.tgz", ["-z"]), ("a.tar.xz", ["-J"]), ("a.tar", []),
        ] {
            _ = run("/usr/bin/bsdtar", make + ["-cf", name, "src"])
            let listed = list(name)
            check(listed.status == 0 && listed.out.contains("./src/sub/n") && listed.out.contains("\\040w.txt time="), "\(name) is listed, with odd characters escaped")
            check(listed.out.contains("type=file size=9"), "\(name) gives sizes")
        }

        _ = run("/usr/bin/ditto", ["-c", "-k", "--keepParent", "src", "mac.zip"])
        try fresh("mac")
        check(tar("-xf", "mac.zip", "-C", "mac").status == 0 && !exists("mac/__MACOSX") && !exists("mac/src/._a.txt"), "Mac metadata makes no extra files")
        check(getxattr(root.appending(path: "mac/src/a.txt").path, "com.test.tag", nil, 0, 0, 0) == 1, "and is put back on the files")

        try fresh("one")
        check(tar("-xf", "plain.zip", "-C", "one", "--", "src/odd \\[1\\]\\*\\?.txt").status == 0 && exists("one/src/odd [1]*?.txt") && !exists("one/src/a.txt"), "one oddly named file can be extracted")

        _ = run("/usr/bin/zip", ["-qr", "-P", "secret", "locked.zip", "src"])
        let locked = list("locked.zip")
        print("note listing a locked archive: status \(locked.status), \(locked.out.split(separator: "\n").count) lines, \(locked.error.prefix(120))")
        try fresh("locked")
        let refused = tar("-xf", "locked.zip", "-C", "locked", "--passphrase", "-")
        check(refused.status != 0 && refused.error.lowercased().contains("passphrase"), "a locked archive is refused and says why")

        for name in ["plain.zip", "a.7z", "a.tgz"] {
            let data = files.contents(atPath: root.appending(path: name).path)!
            files.createFile(atPath: root.appending(path: "cut-\(name)").path, contents: data.prefix(data.count / 2))
            try fresh("cut")
            check(tar("-xf", "cut-\(name)", "-C", "cut").status != 0, "a cut-off \(name) is reported")
        }

        try fresh("work/deep")
        files.createFile(atPath: root.appending(path: "work/escaped.txt").path, contents: Data())
        _ = tar("-cPf", "../../evil.tar", "../escaped.txt", in: "work/deep")
        try files.removeItem(at: root.appending(path: "work/escaped.txt"))
        try fresh("safe/inner")
        check(tar("-xf", "evil.tar", "-C", "safe/inner").status != 0 && !exists("safe/escaped.txt"), "a path that climbs out is refused")

        try files.createSymbolicLink(at: root.appending(path: "work/out"), withDestinationURL: root)
        _ = tar("-cf", "../through.tar", "out", in: "work")
        try files.removeItem(at: root.appending(path: "work/out"))
        try fresh("work/out")
        files.createFile(atPath: root.appending(path: "work/out/through.txt").path, contents: Data())
        _ = tar("-rf", "../through.tar", "out/through.txt", in: "work")
        try fresh("safe2")
        _ = tar("-xf", "through.tar", "-C", "safe2")
        check(!exists("through.txt"), "nothing is written through a link in the archive")
        print("failures:", failures)
        if failures > 0 { try? files.removeItem(at: root); exit(1) }
    }
}
