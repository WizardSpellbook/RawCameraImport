//
//  PhotoScanner.swift
//  CameraPhotoImport
//

import Foundation
import ImageIO

struct PhotoFile: Identifiable, Sendable {
    let id: UUID = UUID()
    let sourceURL: URL
    let captureDate: Date
    let filename: String
}

enum PhotoScanner {
    static let rawExtensions: Set<String> = [
        "cr2", "cr3", "nef", "arw", "dng", "raf", "orf", "rw2",
        "pef", "srw", "iiq", "3fr", "rwl", "nrw", "mef", "x3f"
    ]

    nonisolated static func scan(directory: URL) throws -> [PhotoFile] {
        let keys: [URLResourceKey] = [.nameKey, .isRegularFileKey, .contentModificationDateKey]
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            throw ScanError.cannotEnumerate(directory)
        }

        var files: [PhotoFile] = []
        for case let url as URL in enumerator {
            let ext = url.pathExtension.lowercased()
            guard rawExtensions.contains(ext) else { continue }

            let resources = try? url.resourceValues(forKeys: Set(keys))
            guard resources?.isRegularFile == true else { continue }

            let date = captureDate(from: url)
                ?? resources?.contentModificationDate
                ?? Date()

            files.append(PhotoFile(sourceURL: url, captureDate: date, filename: url.lastPathComponent))
        }
        return files
    }

    nonisolated static func captureDate(from url: URL) -> Date? {
        let options: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldAllowFloat: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let dateStr = exif[kCGImagePropertyExifDateTimeOriginal] as? String
        else { return nil }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.date(from: dateStr)
    }

    enum ScanError: LocalizedError {
        case cannotEnumerate(URL)

        var errorDescription: String? {
            switch self {
            case .cannotEnumerate(let url):
                return "Cannot read directory: \(url.path)"
            }
        }
    }
}
