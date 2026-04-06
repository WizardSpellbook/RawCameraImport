//
//  ImportViewModel.swift
//  CameraPhotoImport
//

import SwiftUI

enum ImportState {
    case idle
    case scanning
    case readyToImport([PhotoFile])
    case importing(ImportProgress)
    case finished(ImportProgress)
}

@Observable
final class ImportViewModel {
    var sourceURL: URL?
    var destinationURL: URL?
    var state: ImportState = .idle
    var pendingConflict: ImportConflict?
    var pendingImportFiles: [PhotoFile]?

    // Selection state for the file list
    var selectedFileIDs: Set<UUID> = []

    // Security-scoped access tokens for URLs restored from bookmarks
    private var sourceAccessActive = false
    private var destinationAccessActive = false

    private var importTask: Task<Void, Never>?
    private var conflictContinuation: CheckedContinuation<ConflictResolution, Never>?

    // MARK: - Recent folders

    var recentSources: [URL] { RecentFolders.urls(for: .source) }
    var recentDestinations: [URL] { RecentFolders.urls(for: .destination) }

    // MARK: - Folder selection

    func selectSource() {
        let panel = makePanel(title: "Select Source Folder")
        if panel.runModal() == .OK, let url = panel.url {
            stopSourceAccess()
            sourceURL = url
            RecentFolders.add(url, for: .source)
            state = .idle
        }
    }

    func selectDestination() {
        let panel = makePanel(title: "Select Destination Folder")
        if panel.runModal() == .OK, let url = panel.url {
            stopDestinationAccess()
            destinationURL = url
            RecentFolders.add(url, for: .destination)
        }
    }

    func setSource(_ url: URL) {
        stopSourceAccess()
        sourceAccessActive = url.startAccessingSecurityScopedResource()
        sourceURL = url
        state = .idle
    }

    func setDestination(_ url: URL) {
        stopDestinationAccess()
        destinationAccessActive = url.startAccessingSecurityScopedResource()
        destinationURL = url
    }

    private func stopSourceAccess() {
        if sourceAccessActive { sourceURL?.stopAccessingSecurityScopedResource() }
        sourceAccessActive = false
    }

    private func stopDestinationAccess() {
        if destinationAccessActive { destinationURL?.stopAccessingSecurityScopedResource() }
        destinationAccessActive = false
    }

    private func makePanel(title: String) -> NSOpenPanel {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        return panel
    }

    // MARK: - Scan

    func scan() {
        guard let src = sourceURL else { return }
        importTask = Task {
            state = .scanning
            do {
                let files = try PhotoScanner.scan(directory: src)
                guard !Task.isCancelled else { return }
                selectedFileIDs = Set(files.map(\.id))
                state = .readyToImport(files)
            } catch {
                state = .idle
            }
        }
    }

    // MARK: - Selection

    func toggleSelection(_ id: UUID) {
        if selectedFileIDs.contains(id) {
            selectedFileIDs.remove(id)
        } else {
            selectedFileIDs.insert(id)
        }
    }

    func selectAll(_ files: [PhotoFile]) {
        selectedFileIDs = Set(files.map(\.id))
    }

    func deselectAll() {
        selectedFileIDs = []
    }

    // MARK: - Import

    /// Filters selected files and shows the confirmation alert.
    func requestImport(from files: [PhotoFile]) {
        let selected = files.filter { selectedFileIDs.contains($0.id) }
        pendingImportFiles = selected
    }

    /// Called when the user confirms the import alert.
    func confirmImport() {
        guard let files = pendingImportFiles, let dst = destinationURL else { return }
        pendingImportFiles = nil
        importTask = Task {
            let importer = PhotoImporter()
            await importer.importFiles(
                files,
                to: dst,
                conflictHandler: { [weak self] conflict in
                    await self?.askUser(about: conflict) ?? .skip
                },
                progressHandler: { [weak self] progress in
                    self?.state = .importing(progress)
                }
            )
            if case .importing(let progress) = state {
                state = .finished(progress)
            }
        }
    }

    func cancelImport() {
        importTask?.cancel()
        importTask = nil
        conflictContinuation?.resume(returning: .skip)
        conflictContinuation = nil
        pendingConflict = nil
        pendingImportFiles = nil
        state = .idle
    }

    func resolveConflict(_ resolution: ConflictResolution) {
        pendingConflict = nil
        conflictContinuation?.resume(returning: resolution)
        conflictContinuation = nil
    }

    // MARK: - Conflict bridge

    private func askUser(about conflict: ImportConflict) async -> ConflictResolution {
        await withCheckedContinuation { continuation in
            conflictContinuation = continuation
            pendingConflict = conflict
        }
    }
}
