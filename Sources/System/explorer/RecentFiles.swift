import CoreServices
import Foundation

public struct RecentFile: Equatable, Sendable {
    public let url: URL
    public let used: Date
}

/// Files the user opened lately, from the Mac's own Spotlight index.
public enum RecentFiles {
    private static let query = """
        kMDItemLastUsedDate >= $time.now(-2592000) && kMDItemContentTypeTree != "public.folder" \
        && kMDItemContentTypeTree != "com.apple.application"
        """

    @concurrent
    public static func load(limit: Int) async -> [RecentFile] {
        guard let search = MDQueryCreate(nil, query as CFString, nil, nil) else { return [] }
        MDQuerySetSearchScope(search, [kMDQueryScopeHome] as CFArray, 0)
        guard MDQueryExecute(search, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
        let library = URL.libraryDirectory.path + "/"
        let found = (0..<MDQueryGetResultCount(search)).compactMap { index -> RecentFile? in
            guard let raw = MDQueryGetResultAtIndex(search, index) else { return nil }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String, !path.hasPrefix(library),
                  let used = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date else { return nil }
            return RecentFile(url: URL(filePath: path), used: used)
        }
        return Array(found.sorted { $0.used > $1.used }.prefix(limit))
    }
}
