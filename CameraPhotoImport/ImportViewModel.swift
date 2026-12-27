//
//  ImportViewModel.swift
//  CameraPhotoImport
//

import SwiftUI

enum ImportState {
    case idle
    case scanning(found: Int)
    case scanFailed(String)
    case ready
    case importing(ImportProgress)
    case finished(ImportProgress)
}

/// Photos captured on the same calendar day, which end up in the same destination folder.
struct PhotoDay: Identifiable {
    let date: Date
    let photos: [PhotoFile]
    var id: Date { date }
}

@Observable
final class ImportViewModel {
    private(set) var sourceURL: URL?
    private(set) var destinationURL: URL?
    private(set) var state: ImportState = .idle
    private(set) var isCancelling = false

    private(set) var photos: [PhotoFile] = []
    private(set) var days: [PhotoDay] = []
    private(set) var selectedIDs: Set<PhotoFile.ID> = []

    private(set) var pendingConflict: ImportConflict?
    var isConfirmingImport = false

    // Cached: resolving bookmarks touches the disk, so it must not happen on every render.
    private(set) var recentSources: [URL] = []
    private(set) var recentDestinations: [URL] = []

    private var scopedSource: URL?
    private var scopedDestination: URL?
    private var scanTask: Task<Void, Never>?
    private var importTask: Task<Void, Never>?
    private var conflictContinuation: CheckedContinuation<ConflictDecision, Never>?

    init() {
        refreshRecents()
        if let last = recentDestinations.first { setDestination(last) }
    }

    // MARK: - Derived state

    var isImporting: Bool {
        if case .importing = state { true } else { false }
    }

    var isReady: Bool {
        if case .ready = state { true } else { false }
    }

    var canRescan: Bool { sourceURL != nil && !isImporting }
    var canImport: Bool { isReady && destinationURL != nil && !selectedIDs.isEmpty }

    var selectedPhotos: [PhotoFile] { photos.filter { selectedIDs.contains($0.id) } }
    var selectedBytes: Int64 { selectedPhotos.reduce(0) { $0 + $1.fileSize } }

    // MARK: - Folders

    func refreshRecents() {
        recentSources = RecentFolders.urls(for: .source)
        recentDestinations = RecentFolders.urls(for: .destination)
    }

    func browseSource() {
        guard !isImporting, let url = chooseFolder(message: "Choose a camera card or folder with RAW photos")
        else { return }
        setSource(url)
    }

    func browseDestination() {
        guard !isImporting, let url = chooseFolder(message: "Choose where to organise your photos")
        else { return }
        setDestination(url)
    }

    func setSource(_ url: URL) {
        guard !isImporting else { return }
        scanTask?.cancel()
        scopedSource?.stopAccessingSecurityScopedResource()
        scopedSource = url.startAccessingSecurityScopedResource() ? url : nil
        sourceURL = url
        RecentFolders.add(url, for: .source)
        refreshRecents()
        scan()
    }

    func setDestination(_ url: URL) {
        guard !isImporting else { return }
        scopedDestination?.stopAccessingSecurityScopedResource()
        scopedDestination = url.startAccessingSecurityScopedResource() ? url : nil
        destinationURL = url
        RecentFolders.add(url, for: .destination)
        refreshRecents()
    }

    private func chooseFolder(message: String) -> URL? {
        let panel = NSOpenPanel()
        panel.message = message
        panel.prompt = "Choose"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    // MARK: - Scan

    func scan() {
        guard let sourceURL, !isImporting else { return }
        scanTask?.cancel()
        setPhotos([])
        state = .scanning(found: 0)

        scanTask = Task {
            do {
                let found = try await PhotoScanner.scan(directory: sourceURL) { count in
                    if !Task.isCancelled { self.state = .scanning(found: count) }
                }
                guard !Task.isCancelled else { return }
                setPhotos(found)
                state = .ready
            } catch {
                guard !Task.isCancelled else { return }
                state = .scanFailed(error.localizedDescription)
            }
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        state = .idle
    }

    private func setPhotos(_ newPhotos: [PhotoFile]) {
        photos = newPhotos
        selectedIDs = Set(newPhotos.map(\.id))
        days = Dictionary(grouping: newPhotos) {
            Calendar(identifier: .gregorian).startOfDay(for: $0.captureDate)
        }
        .map { PhotoDay(date: $0.key, photos: $0.value) }
        .sorted { $0.date > $1.date }
    }

    // MARK: - Selection

    func toggle(_ photo: PhotoFile) {
        if selectedIDs.remove(photo.id) == nil { selectedIDs.insert(photo.id) }
    }

    func isFullySelected(_ day: PhotoDay) -> Bool {
        day.photos.allSatisfy { selectedIDs.contains($0.id) }
    }

    func toggle(_ day: PhotoDay) {
        let ids = day.photos.map(\.id)
        if isFullySelected(day) {
            selectedIDs.subtract(ids)
        } else {
            selectedIDs.formUnion(ids)
        }
    }

    func selectAll() { selectedIDs = Set(photos.map(\.id)) }
    func deselectAll() { selectedIDs = [] }

    // MARK: - Import

    func startImport() {
        guard canImport, let destinationURL else { return }
        let files = selectedPhotos
        isCancelling = false
        state = .importing(ImportProgress(files: files))

        importTask = Task {
            let result = await PhotoImporter.importFiles(
                files,
                to: destinationURL,
                onConflict: { await self.askUser(about: $0) },
                onProgress: { self.state = .importing($0) }
            )
            isCancelling = false
            state = .finished(result)
        }
    }

    /// Stops after the file being copied right now; the import task then reports what was done.
    func cancelImport() {
        guard isImporting else { return }
        isCancelling = true
        importTask?.cancel()
        resolveConflict(ConflictDecision(resolution: .cancelImport))
    }

    /// Returns to the photo grid. After a clean import nothing stays selected; otherwise the selection
    /// is kept so the import can be retried (finished files are recognised and skipped).
    func dismissResult() {
        guard case .finished(let result) = state else { return }
        if !result.wasCancelled && result.failures.isEmpty { deselectAll() }
        state = .ready
    }

    func showDestinationInFinder() {
        if let destinationURL { NSWorkspace.shared.open(destinationURL) }
    }

    // MARK: - Conflicts

    func resolveConflict(_ decision: ConflictDecision) {
        pendingConflict = nil
        conflictContinuation?.resume(returning: decision)
        conflictContinuation = nil
    }

    private func askUser(about conflict: ImportConflict) async -> ConflictDecision {
        guard !Task.isCancelled else { return ConflictDecision(resolution: .cancelImport) }
        return await withCheckedContinuation { continuation in
            conflictContinuation = continuation
            pendingConflict = conflict
        }
    }
}
