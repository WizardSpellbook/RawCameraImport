//
//  PhotoImporter.swift
//  CameraPhotoImport
//

import Foundation

nonisolated struct ImportFailure: Identifiable, Sendable {
    let id = UUID()
    let filename: String
    let reason: String
}

nonisolated struct ImportProgress: Sendable {
    let total: Int
    let totalBytes: Int64
    var processedBytes: Int64 = 0
    var currentFilename = ""
    var copied = 0
    var replaced = 0
    var skipped = 0
    /// Files whose exact copy was already in the destination.
    var alreadyImported = 0
    var failures: [ImportFailure] = []
    var wasCancelled = false

    init(files: [PhotoFile]) {
        total = files.count
        totalBytes = files.reduce(0) { $0 + $1.fileSize }
    }

    var completed: Int { copied + replaced + skipped + alreadyImported + failures.count }
    var fraction: Double { totalBytes > 0 ? min(1, Double(processedBytes) / Double(totalBytes)) : 0 }
}

nonisolated struct ImportConflict: Identifiable, Sendable {
    let id = UUID()
    let file: PhotoFile
    let destinationURL: URL
}

nonisolated enum ConflictResolution: Sendable {
    case replace, keepBoth, skip, cancelImport
}

nonisolated struct ConflictDecision: Sendable {
    let resolution: ConflictResolution
    var appliesToAll = false
}

/// Copies photos into `destination/YYYY/YYYY-MM-DD/`.
///
/// Safety rules:
/// - Every copy goes to a hidden temporary file first and is then renamed into place, so a failed or
///   interrupted copy never damages an existing photo or leaves a partial one under its real name.
/// - "Replace" never touches a file written during this run or a file that is itself being imported;
///   those cases keep both files instead.
nonisolated enum PhotoImporter {
    @concurrent
    static func importFiles(
        _ files: [PhotoFile],
        to destination: URL,
        onConflict: @MainActor @Sendable (ImportConflict) async -> ConflictDecision,
        onProgress: @MainActor @Sendable (ImportProgress) -> Void
    ) async -> ImportProgress {
        var progress = ImportProgress(files: files)
        var protectedPaths = Set(files.map { pathKey($0.sourceURL) })
        var standingResolution: ConflictResolution?

        for file in files {
            if Task.isCancelled {
                progress.wasCancelled = true
                break
            }
            progress.currentFilename = file.filename
            await onProgress(progress)

            do {
                let target = folder(for: file.captureDate, in: destination).appending(component: file.filename)

                switch availability(of: target, for: file.sourceURL) {
                case .alreadyImported:
                    progress.alreadyImported += 1

                case .free(let freeURL) where freeURL == target || protectedPaths.contains(pathKey(target)):
                    try copy(file.sourceURL, to: freeURL, replacing: false)
                    protectedPaths.insert(pathKey(freeURL))
                    progress.copied += 1

                case .free(let freeURL):
                    let resolution: ConflictResolution
                    if let standingResolution {
                        resolution = standingResolution
                    } else {
                        let decision = await onConflict(ImportConflict(file: file, destinationURL: target))
                        resolution = decision.resolution
                        if decision.appliesToAll { standingResolution = resolution }
                    }

                    switch resolution {
                    case .replace:
                        try copy(file.sourceURL, to: target, replacing: true)
                        protectedPaths.insert(pathKey(target))
                        progress.replaced += 1
                    case .keepBoth:
                        try copy(file.sourceURL, to: freeURL, replacing: false)
                        protectedPaths.insert(pathKey(freeURL))
                        progress.copied += 1
                    case .skip:
                        progress.skipped += 1
                    case .cancelImport:
                        progress.wasCancelled = true
                        return progress
                    }
                }
            } catch {
                progress.failures.append(ImportFailure(filename: file.filename, reason: error.localizedDescription))
            }
            progress.processedBytes += file.fileSize
        }
        return progress
    }

    static func folder(for date: Date, in destination: URL) -> URL {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        let year = String(format: "%04d", parts.year ?? 0)
        let day = String(format: "%@-%02d-%02d", year, parts.month ?? 0, parts.day ?? 0)
        return destination.appending(components: year, day, directoryHint: .isDirectory)
    }

    // MARK: - Naming

    private enum Availability {
        /// First unused name: the target itself, or a numbered variant (`IMG_0001-2.CR3`).
        case free(URL)
        case alreadyImported
    }

    private static func availability(of target: URL, for source: URL) -> Availability {
        let stem = target.deletingPathExtension().lastPathComponent
        let folder = target.deletingLastPathComponent()
        var candidate = target
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path(percentEncoded: false)) {
            if isSamePhoto(source, candidate) { return .alreadyImported }
            candidate = folder.appending(component: "\(stem)-\(number).\(target.pathExtension)")
            number += 1
        }
        return .free(candidate)
    }

    /// Compares size plus the first and last megabyte. RAW headers hold the EXIF block and usually the
    /// preview, so this tells shots apart without reading whole files back from the card.
    private static func isSamePhoto(_ a: URL, _ b: URL) -> Bool {
        if pathKey(a) == pathKey(b) { return true }
        guard let handleA = try? FileHandle(forReadingFrom: a),
              let handleB = try? FileHandle(forReadingFrom: b)
        else { return false }
        defer {
            try? handleA.close()
            try? handleB.close()
        }
        do {
            let size = try handleA.seekToEnd()
            guard try handleB.seekToEnd() == size else { return false }
            let chunk = 1 << 20
            for offset in [0, size > UInt64(chunk) ? size - UInt64(chunk) : 0] {
                try handleA.seek(toOffset: offset)
                try handleB.seek(toOffset: offset)
                guard try handleA.read(upToCount: chunk) == handleB.read(upToCount: chunk) else { return false }
            }
            return true
        } catch {
            return false
        }
    }

    private static func pathKey(_ url: URL) -> String {
        url.resolvingSymlinksInPath().path(percentEncoded: false).lowercased()
    }

    // MARK: - Copying

    private static func copy(_ source: URL, to target: URL, replacing: Bool) throws {
        let fileManager = FileManager.default
        let folder = target.deletingLastPathComponent()
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

        let temporary = folder.appending(component: ".importing-\(UUID().uuidString)")
        do {
            try fileManager.copyItem(at: source, to: temporary)
            // Photos protected in-camera arrive locked, and a locked file cannot be renamed or removed.
            try unlock(temporary)
            guard try size(of: temporary) == size(of: source) else {
                throw CocoaError(.fileWriteUnknown)
            }
            if replacing {
                // rename(2) swaps the file atomically, so the old photo survives any failure.
                let result = rename(
                    temporary.path(percentEncoded: false),
                    target.path(percentEncoded: false)
                )
                if result != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            } else {
                try fileManager.moveItem(at: temporary, to: target)
            }
        } catch {
            try? unlock(temporary)
            try? fileManager.removeItem(at: temporary)
            throw error
        }
    }

    private static func unlock(_ url: URL) throws {
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: url.path(percentEncoded: false))
    }

    private static func size(of url: URL) throws -> UInt64 {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try handle.seekToEnd()
    }
}
