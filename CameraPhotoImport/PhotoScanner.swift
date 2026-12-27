//
//  PhotoScanner.swift
//  CameraPhotoImport
//

import Foundation
import ImageIO

nonisolated struct PhotoFile: Identifiable, Hashable, Sendable {
    let sourceURL: URL
    let captureDate: Date
    /// True when the photo had no readable EXIF date and the file's modification date is used instead.
    let isDateEstimated: Bool
    let fileSize: Int64

    var id: URL { sourceURL }
    var filename: String { sourceURL.lastPathComponent }
}

nonisolated enum PhotoScanner {
    static let rawExtensions: Set<String> = [
        "cr2", "cr3", "nef", "arw", "dng", "raf", "orf", "rw2",
        "pef", "srw", "iiq", "3fr", "rwl", "nrw", "mef", "x3f"
    ]

    /// Recursively finds RAW files, oldest first. Runs off the main actor and honours task cancellation.
    @concurrent
    static func scan(
        directory: URL,
        onProgress: @MainActor @Sendable (_ found: Int) -> Void = { _ in }
    ) async throws -> [PhotoFile] {
        // The enumerator silently yields nothing for an unreadable root, so surface that error first.
        _ = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)

        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSURLErrorKey: directory])
        }

        var files: [PhotoFile] = []
        while let url = enumerator.nextObject() as? URL {
            try Task.checkCancellation()
            guard rawExtensions.contains(url.pathExtension.lowercased()),
                  let resources = try? url.resourceValues(forKeys: keys),
                  resources.isRegularFile == true
            else { continue }

            let exifDate = autoreleasepool { captureDate(from: url) }
            files.append(PhotoFile(
                sourceURL: url,
                captureDate: exifDate ?? resources.contentModificationDate ?? Date(),
                isDateEstimated: exifDate == nil,
                fileSize: Int64(resources.fileSize ?? 0)
            ))
            if files.count.isMultiple(of: 20) { await onProgress(files.count) }
        }

        return files.sorted {
            ($0.captureDate, $0.sourceURL.path) < ($1.captureDate, $1.sourceURL.path)
        }
    }

    static func captureDate(from url: URL) -> Date? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let string = exif[kCGImagePropertyExifDateTimeOriginal] as? String
        else { return nil }
        return parseExifDate(string)
    }

    /// Parses `yyyy:MM:dd HH:mm:ss` as the camera's wall-clock time. The EXIF UTC offset is ignored on
    /// purpose: a photo belongs in the folder of the day the photographer experienced.
    static func parseExifDate(_ string: String) -> Date? {
        let parts = string.split(whereSeparator: { ": ".contains($0) }).map { Int($0) }
        guard parts.count == 6,
              let year = parts[0], let month = parts[1], let day = parts[2],
              let hour = parts[3], let minute = parts[4], let second = parts[5],
              year > 0, (1...12).contains(month), (1...31).contains(day),
              (0...23).contains(hour), (0...59).contains(minute), (0...60).contains(second)
        else { return nil }
        return Calendar(identifier: .gregorian).date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute, second: second
        ))
    }
}
