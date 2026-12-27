//
//  ContentView.swift
//  CameraPhotoImport
//

import SwiftUI

struct ContentView: View {
    @Bindable var viewModel: ImportViewModel

    var body: some View {
        VStack(spacing: 0) {
            folderBar
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if showsActionBar {
                Divider()
                actionBar
            }
        }
        .frame(minWidth: 680, minHeight: 480)
        .sheet(item: Binding(get: { viewModel.pendingConflict }, set: { _ in })) { conflict in
            ConflictResolutionView(conflict: conflict, onResolve: viewModel.resolveConflict)
                .id(conflict.id)
        }
        .alert(
            viewModel.selectedIDs.count == 1 ? "Import 1 photo?" : "Import \(viewModel.selectedIDs.count) photos?",
            isPresented: $viewModel.isConfirmingImport
        ) {
            Button("Import") { viewModel.startImport() }
                .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) {}
        } message: {
            if let destination = viewModel.destinationURL {
                Text("They will be copied into dated folders in “\(FileManager.default.displayName(atPath: destination.path))”. The originals stay where they are.")
            }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in
            viewModel.refreshRecents()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in
            viewModel.refreshRecents()
        }
    }

    // MARK: - Folders

    private var folderBar: some View {
        HStack(spacing: 10) {
            FolderPicker(
                title: "Import from",
                placeholder: "Camera card or folder",
                systemImage: "sdcard",
                url: viewModel.sourceURL,
                recents: viewModel.recentSources,
                onBrowse: viewModel.browseSource,
                onSelect: viewModel.setSource
            )
            Image(systemName: "arrow.right")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            FolderPicker(
                title: "Organise into",
                placeholder: "Photo library folder",
                systemImage: "folder",
                url: viewModel.destinationURL,
                recents: viewModel.recentDestinations,
                onBrowse: viewModel.browseDestination,
                onSelect: viewModel.setDestination
            )
        }
        .padding(16)
        .disabled(viewModel.isImporting)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle:
            ContentUnavailableView {
                Label("Import RAW Photos", systemImage: "camera")
            } description: {
                Text("Choose a camera card or folder, or drop one on “Import from”. Photos are copied into folders by capture date.")
            } actions: {
                if viewModel.sourceURL == nil {
                    Button("Choose Source…") { viewModel.browseSource() }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Scan Again") { viewModel.scan() }
                        .buttonStyle(.borderedProminent)
                }
            }

        case .scanning(let found):
            VStack(spacing: 12) {
                ProgressView()
                Text(found == 0 ? "Looking for RAW photos…" : "Found ^[\(found) photo](inflect: true)…")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Button("Cancel") { viewModel.cancelScan() }
                    .keyboardShortcut(.cancelAction)
            }

        case .scanFailed(let reason):
            ContentUnavailableView {
                Label("Couldn’t Read This Folder", systemImage: "exclamationmark.triangle")
            } description: {
                Text(reason)
            } actions: {
                Button("Try Again") { viewModel.scan() }
            }

        case .ready where viewModel.photos.isEmpty:
            ContentUnavailableView {
                Label("No RAW Photos Found", systemImage: "photo.on.rectangle.angled")
            } description: {
                Text("This folder and its subfolders contain no supported RAW files.")
            } actions: {
                Button("Choose Another Folder…") { viewModel.browseSource() }
            }

        case .ready, .importing:
            PhotoGridView(viewModel: viewModel)
                .disabled(viewModel.isImporting)

        case .finished(let result):
            ImportResultView(
                result: result,
                onShowInFinder: viewModel.showDestinationInFinder,
                onDone: viewModel.dismissResult
            )
        }
    }

    // MARK: - Action bar

    private var showsActionBar: Bool {
        viewModel.isImporting || (viewModel.isReady && !viewModel.photos.isEmpty)
    }

    @ViewBuilder
    private var actionBar: some View {
        if case .importing(let progress) = viewModel.state {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: progress.fraction)
                    HStack {
                        Text("\(progress.completed) of \(progress.total)")
                            .monospacedDigit()
                        Spacer()
                        Text(viewModel.isCancelling ? "Finishing current photo…" : progress.currentFilename)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Button("Cancel") { viewModel.cancelImport() }
                    .disabled(viewModel.isCancelling)
            }
            .padding(16)
        } else {
            HStack(spacing: 12) {
                Text("\(viewModel.selectedIDs.count) of \(viewModel.photos.count) selected · \(viewModel.selectedBytes, format: .byteCount(style: .file))")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Button("Select All") { viewModel.selectAll() }
                    .disabled(viewModel.selectedIDs.count == viewModel.photos.count)
                Button("Deselect All") { viewModel.deselectAll() }
                    .disabled(viewModel.selectedIDs.isEmpty)
                Spacer()
                if viewModel.destinationURL == nil {
                    Button("Choose Destination…") { viewModel.browseDestination() }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Import ^[\(viewModel.selectedIDs.count) Photo](inflect: true)") {
                        viewModel.isConfirmingImport = true
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!viewModel.canImport)
                }
            }
            .padding(16)
        }
    }
}

private struct ImportResultView: View {
    let result: ImportProgress
    let onShowInFinder: () -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: symbol)
                .font(.system(size: 48))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(title)
                .font(.title2.weight(.semibold))

            HStack(spacing: 32) {
                stat("Copied", result.copied)
                if result.replaced > 0 { stat("Replaced", result.replaced) }
                if result.alreadyImported > 0 { stat("Already Imported", result.alreadyImported) }
                if result.skipped > 0 { stat("Skipped", result.skipped) }
                if !result.failures.isEmpty { stat("Failed", result.failures.count) }
                if result.wasCancelled { stat("Not Processed", result.total - result.completed) }
            }

            if !result.failures.isEmpty {
                List(result.failures) { failure in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(failure.filename)
                        Text(failure.reason)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .textSelection(.enabled)
                }
                .frame(maxWidth: 520, maxHeight: 200)
                .clipShape(.rect(cornerRadius: 8))
            }

            HStack {
                Button("Show in Finder", action: onShowInFinder)
                Button("Done", action: onDone)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
    }

    private var title: LocalizedStringKey {
        if result.wasCancelled { "Import Cancelled" }
        else if !result.failures.isEmpty { "Some Photos Weren’t Imported" }
        else { "Import Complete" }
    }

    private var symbol: String {
        if result.wasCancelled { "xmark.circle.fill" }
        else if !result.failures.isEmpty { "exclamationmark.triangle.fill" }
        else { "checkmark.circle.fill" }
    }

    private var tint: Color {
        if result.wasCancelled { .secondary }
        else if !result.failures.isEmpty { .orange }
        else { .green }
    }

    private func stat(_ label: LocalizedStringKey, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text(value, format: .number)
                .font(.title2.monospacedDigit().weight(.semibold))
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ContentView(viewModel: ImportViewModel())
}
