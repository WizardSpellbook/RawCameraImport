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
        guard let bookmark = try? url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else { return }

        var bookmarks = stored(for: role)

        // Remove any existing entry that resolves to the same path
        bookmarks.removeAll { data in
            var stale = false
            let existing = try? URL(
                resolvingBookmarkData: data,
                options: .withSecurityScope,
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
            return existing?.standardizedFileURL == url.standardizedFileURL
        }

        bookmarks.insert(bookmark, at: 0)
        if bookmarks.count > maxCount {
            bookmarks = Array(bookmarks.prefix(maxCount))
        }
        UserDefaults.standard.set(bookmarks, forKey: role.rawValue)
    }

    /// Returns resolved URLs for stored bookmarks. Stale or unresolvable entries are silently dropped.
    static func urls(for role: Role) -> [URL] {
        var valid: [Data] = []
        var result: [URL] = []

        for data in stored(for: role) {
            var stale = false
            guard let url = try? URL(
                resolvingBookmarkData: data,
                options: .withSecurityScope,
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            ), !stale else { continue }
            valid.append(data)
            result.append(url)
        }

        // Rewrite dropping stale entries
        if valid.count != stored(for: role).count {
            UserDefaults.standard.set(valid, forKey: role.rawValue)
        }
        return result
    }

    private static func stored(for role: Role) -> [Data] {
        UserDefaults.standard.array(forKey: role.rawValue) as? [Data] ?? []
    }
}
