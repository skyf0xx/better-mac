import AppKit
import DeskCore
import DeskSystem

/// Archives as read-only folders.
extension PaneController {
    /// Where opening an item leads, or nil for a file that opens in an app.
    func destination(of item: FolderItem) -> ExplorerLocation? {
        if let archive = location.archive {
            return item.isFolder ? .archive(archive.file, inside: path(of: item, in: archive.inside)) : nil
        }
        if item.isFolder { return .at(item.url) }
        if let folder = FileLink.folder(of: item.url) { return .at(folder) }
        return ArchiveFile.isArchive(item.url) ? .archive(item.url, inside: "") : nil
    }

    /// The archive that "Extract all" works on: the one shown, or the one selected.
    var extractable: URL? {
        if let archive = location.archive { return archive.file }
        let chosen = selectedItems
        return chosen.count == 1 && !chosen[0].isFolder && ArchiveFile.isArchive(chosen[0].url) ? chosen[0].url : nil
    }

    func extractArchive() {
        guard let file = extractable else { return }
        let start = location
        Task { [weak self] in
            let made = await FileOperations.shared.extract(file, window: self?.view.window)
            if let made, let self, location == start { go(to: .at(made)) }
        }
    }

    func openFromArchive(_ item: FolderItem) {
        guard let archive = location.archive else { return }
        let path = path(of: item, in: archive.inside)
        Task { [weak self] in
            do throws(ArchiveProblem) {
                let copy = try await ArchiveReader.openableCopy(of: path, in: archive.file)
                self?.open(file: copy)
            } catch {
                await FileOperations.shared.report("opened", [OperationFailure(name: item.name, reason: error.reason)], window: self?.view.window)
            }
        }
    }

    func readArchive(_ archive: (file: URL, inside: String)) async -> Result<[FolderItem], FolderError> {
        guard FileManager.default.fileExists(atPath: archive.file.path) else { return .failure(.missing) }
        do throws(ArchiveProblem) {
            let index = try await ArchiveReader.shared.index(of: archive.file)
            return index.items(in: archive.file, inside: archive.inside).map { .success($0) } ?? .failure(.missing)
        } catch {
            return .failure(.unreadable(error.reason))
        }
    }

    private func path(of item: FolderItem, in folder: String) -> String { folder.isEmpty ? item.name : "\(folder)/\(item.name)" }
}

extension FileOperations {
    /// Returns the new folder.
    func extract(_ file: URL, window: NSWindow?) async -> URL? {
        let name = file.lastPathComponent
        let result = await withProgress("Extracting “\(name)”", window: window) { control, _ in
            var result = TransferResult()
            do throws(ArchiveProblem) {
                let total = try await ArchiveReader.shared.index(of: file).totalSize
                result.made = [try await ArchiveReader.extract(file, total: total, control: control)]
            } catch {
                if error == .cancelled { result.wasCancelled = true } else { result.failures = [OperationFailure(name: name, reason: error.reason)] }
            }
            return result
        }
        remember("Extract", result.made.map(UndoStep.made))
        await report("extracted", result.failures, window: window)
        return result.made.first
    }
}
