//
//  RecentFolders.swift
//  CameraPhotoImport
//

import Foundation

enum RecentFolders {
    enum Role: String {
        case source = "recentSources"
        case destination = "recentDestinations"
    }

    static let maxCount = 5

    /// Persists a security-scoped bookmark for `url` at the front of the recents list for `role`.
    static func add(_ url: URL, for role: Role) {
        guard let bookmark = makeBookmark(for: url) else { return }
        var bookmarks = stored(for: role)
        bookmarks.removeAll { resolve($0)?.url.standardizedFileURL == url.standardizedFileURL }
        bookmarks.insert(bookmark, at: 0)
        UserDefaults.standard.set(Array(bookmarks.prefix(maxCount)), forKey: role.rawValue)
    }

    /// Returns the folders that are reachable right now. Entries that cannot be resolved are kept in
    /// storage, because a camera card that is currently ejected will usually come back.
    static func urls(for role: Role) -> [URL] {
        var bookmarks = stored(for: role)
        var result: [URL] = []
        var refreshed = false

        for index in bookmarks.indices {
            guard let (url, isStale) = resolve(bookmarks[index]) else { continue }
            result.append(url)
            if isStale, let bookmark = refreshBookmark(for: url) {
                bookmarks[index] = bookmark
                refreshed = true
            }
        }
        if refreshed { UserDefaults.standard.set(bookmarks, forKey: role.rawValue) }
        return result
    }

    private static func resolve(_ data: Data) -> (url: URL, isStale: Bool)? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope, .withoutUI, .withoutMounting],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else { return nil }
        return (url, isStale)
    }

    private static func refreshBookmark(for url: URL) -> Data? {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        return makeBookmark(for: url)
    }

    private static func makeBookmark(for url: URL) -> Data? {
        try? url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    private static func stored(for role: Role) -> [Data] {
        UserDefaults.standard.array(forKey: role.rawValue) as? [Data] ?? []
    }
}
