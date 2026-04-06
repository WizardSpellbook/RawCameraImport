//
//  PhotoImporter.swift
//  CameraPhotoImport
//

import Foundation

struct ImportProgress: Sendable {
    var total: Int
    var completed: Int = 0
    var currentFilename: String = ""
    var skipped: Int = 0
    var replaced: Int = 0
    var errors: [(filename: String, reason: String)] = []

    var fraction: Double { total > 0 ? Double(completed) / Double(total) : 0 }
}

struct ImportConflict: Identifiable, Sendable {
    let id: UUID = UUID()
    let file: PhotoFile
    let destinationURL: URL
}

enum ConflictResolution: Sendable {
    case replace
    case replaceAll
    case skip
    case skipAll
}

actor PhotoImporter {
    private var replaceAll = false
    private var skipAll = false

    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "en_US_POSIX")
        return cal
    }()

    private let yearFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    private let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    func importFiles(
        _ files: [PhotoFile],
        to destination: URL,
        conflictHandler: @Sendable (ImportConflict) async -> ConflictResolution,
        progressHandler: @MainActor @Sendable (ImportProgress) -> Void
    ) async {
        replaceAll = false
        skipAll = false

        var progress = ImportProgress(total: files.count)

        for file in files {
            guard !Task.isCancelled else { break }

            progress.currentFilename = file.filename
            await progressHandler(progress)

            let year = yearFormatter.string(from: file.captureDate)
            let date = dateFormatter.string(from: file.captureDate)
            let destDir = destination.appending(components: year, date)
            let destURL = destDir.appending(component: file.filename)

            do {
                try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)

                if FileManager.default.fileExists(atPath: destURL.path) {
                    if skipAll {
                        progress.skipped += 1
                        progress.completed += 1
                        await progressHandler(progress)
                        continue
                    }

                    let resolution: ConflictResolution
                    if replaceAll {
                        resolution = .replace
                    } else {
                        let conflict = ImportConflict(file: file, destinationURL: destURL)
                        resolution = await conflictHandler(conflict)
                    }

                    switch resolution {
                    case .skip:
                        progress.skipped += 1
                        progress.completed += 1
                        await progressHandler(progress)
                        continue
                    case .skipAll:
                        skipAll = true
                        progress.skipped += 1
                        progress.completed += 1
                        await progressHandler(progress)
                        continue
                    case .replaceAll:
                        replaceAll = true
                        fallthrough
                    case .replace:
                        try FileManager.default.removeItem(at: destURL)
                        try FileManager.default.copyItem(at: file.sourceURL, to: destURL)
                        progress.replaced += 1
                    }
                } else {
                    try FileManager.default.copyItem(at: file.sourceURL, to: destURL)
                }
            } catch {
                progress.errors.append((file.filename, error.localizedDescription))
            }

            progress.completed += 1
            await progressHandler(progress)
        }
    }
}
