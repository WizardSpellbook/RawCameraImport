//
//  ContentView.swift
//  CameraPhotoImport
//

import SwiftUI

struct ContentView: View {
    @State private var viewModel = ImportViewModel()

    var body: some View {
        VStack(spacing: 0) {
            folderSelectionSection
            Divider()
            contentSection
            progressStrip
        }
        .frame(minWidth: 600, minHeight: isExpanded ? 400 : nil)
        .fixedSize(horizontal: false, vertical: !isExpanded)
        .animation(.easeInOut(duration: 0.2), value: isExpanded)
        .sheet(item: $viewModel.pendingConflict) { conflict in
            ConflictResolutionView(conflict: conflict) { resolution in
                viewModel.resolveConflict(resolution)
            }
        }
        .alert(
            importAlertTitle,
            isPresented: .init(
                get: { viewModel.pendingImportFiles != nil },
                set: { if !$0 { viewModel.pendingImportFiles = nil } }
            ),
            presenting: viewModel.pendingImportFiles
        ) { files in
            Button("Import \(files.count) file\(files.count == 1 ? "" : "s")") {
                viewModel.confirmImport()
            }
            .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) {
                viewModel.pendingImportFiles = nil
            }
        } message: { files in
            if let dst = viewModel.destinationURL {
                Text("Copy \(files.count) RAW file\(files.count == 1 ? "" : "s") to \(dst.path(percentEncoded: false))?")
            }
        }
    }

    // MARK: - Folder Selection

    private var folderSelectionSection: some View {
        VStack(spacing: 12) {
            folderRow(
                label: "Source",
                url: viewModel.sourceURL,
                placeholder: "Select a folder to import from",
                recents: viewModel.recentSources,
                onBrowse: { viewModel.selectSource() },
                onSelectRecent: { viewModel.setSource($0) }
            )
            folderRow(
                label: "Destination",
                url: viewModel.destinationURL,
                placeholder: "Select a folder to organize photos into",
                recents: viewModel.recentDestinations,
                onBrowse: { viewModel.selectDestination() },
                onSelectRecent: { viewModel.setDestination($0) }
            )
        }
        .padding()
    }

    private func folderRow(
        label: String,
        url: URL?,
        placeholder: String,
        recents: [URL],
        onBrowse: @escaping () -> Void,
        onSelectRecent: @escaping (URL) -> Void
    ) -> some View {
        HStack {
            Text(label)
                .frame(width: 80, alignment: .trailing)
                .foregroundStyle(.secondary)
            Group {
                if let url {
                    Text(url.path(percentEncoded: false))
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text(placeholder)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Menu("Choose…") {
                Button("Browse…", action: onBrowse)
                if !recents.isEmpty {
                    Divider()
                    ForEach(recents, id: \.self) { recent in
                        Button(recent.lastPathComponent) {
                            onSelectRecent(recent)
                        }
                    }
                }
            }
            .fixedSize()
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var contentSection: some View {
        switch viewModel.state {
        case .idle, .scanning:
            idleView
        case .readyToImport(let files):
            fileListView(files: files)
        case .importing(let progress):
            importingView(progress: progress)
        case .finished(let progress):
            finishedView(progress: progress)
        }
    }

    private var isExpanded: Bool {
        switch viewModel.state {
        case .readyToImport, .importing, .finished: return true
        default: return false
        }
    }

    private var importAlertTitle: String {
        guard let files = viewModel.pendingImportFiles else { return "" }
        return files.isEmpty ? "No Files Selected" : "Ready to Import"
    }

    // MARK: - Idle

    private var idleView: some View {
        HStack {
            if viewModel.sourceURL == nil || viewModel.destinationURL == nil {
                Text("Select source and destination folders to begin.")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if viewModel.sourceURL != nil && viewModel.destinationURL != nil {
                Button("Scan") { viewModel.scan() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding()
    }

    // MARK: - File List

    private func fileListView(files: [PhotoFile]) -> some View {
        VStack(spacing: 0) {
            // Select All / Deselect All toolbar
            HStack {
                Text("\(viewModel.selectedFileIDs.count) of \(files.count) selected")
                    .foregroundStyle(.secondary)
                    .font(.subheadline)
                Spacer()
                Button("Select All") { viewModel.selectAll(files) }
                    .disabled(viewModel.selectedFileIDs.count == files.count)
                Button("Deselect All") { viewModel.deselectAll() }
                    .disabled(viewModel.selectedFileIDs.isEmpty)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

            Divider()

            List(files) { file in
                HStack(spacing: 10) {
                    Toggle(
                        isOn: Binding(
                            get: { viewModel.selectedFileIDs.contains(file.id) },
                            set: { _ in viewModel.toggleSelection(file.id) }
                        )
                    ) {
                        EmptyView()
                    }
                    .toggleStyle(.checkbox)
                    .labelsHidden()

                    VStack(alignment: .leading, spacing: 2) {
                        Text(file.filename)
                        Text(file.captureDate.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Divider()

            // Bottom bar
            HStack {
                Button("Rescan") { viewModel.scan() }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Import \(viewModel.selectedFileIDs.count) file\(viewModel.selectedFileIDs.count == 1 ? "" : "s")") {
                    viewModel.requestImport(from: files)
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.selectedFileIDs.isEmpty || viewModel.destinationURL == nil)
            }
            .padding()
        }
    }

    // MARK: - Importing

    private func importingView(progress: ImportProgress) -> some View {
        VStack(spacing: 0) {
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Text("\(progress.completed) of \(progress.total) copied")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { viewModel.cancelImport() }
                    .buttonStyle(.bordered)
            }
            .padding()
        }
    }

    // MARK: - Finished

    private func finishedView(progress: ImportProgress) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 40))
                .foregroundStyle(.green)
            Text("Import Complete")
                .font(.headline)
            HStack(spacing: 24) {
                statBadge(label: "Copied", value: progress.completed - progress.skipped - progress.replaced - progress.errors.count)
                statBadge(label: "Replaced", value: progress.replaced)
                statBadge(label: "Skipped", value: progress.skipped)
                if !progress.errors.isEmpty {
                    statBadge(label: "Errors", value: progress.errors.count)
                        .foregroundStyle(.red)
                }
            }
            if !progress.errors.isEmpty {
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(progress.errors, id: \.filename) { err in
                            Text("• \(err.filename): \(err.reason)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                }
                .frame(maxHeight: 100)
            }
            Button("Done") { viewModel.state = .idle }
                .buttonStyle(.borderedProminent)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func statBadge(label: String, value: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.title2.monospacedDigit())
                .fontWeight(.semibold)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Progress Strip

    @ViewBuilder
    private var progressStrip: some View {
        switch viewModel.state {
        case .scanning:
            progressStripContent(label: "Scanning for RAW files…", value: nil, filename: nil)
        case .importing(let progress):
            progressStripContent(
                label: "\(progress.completed) of \(progress.total)",
                value: progress.fraction,
                filename: progress.currentFilename
            )
        default:
            EmptyView()
        }
    }

    private func progressStripContent(label: String, value: Double?, filename: String?) -> some View {
        VStack(spacing: 4) {
            Divider()
            VStack(spacing: 6) {
                if let value {
                    ProgressView(value: value)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                }
                HStack {
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let filename, !filename.isEmpty {
                        Text(filename)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }
}

#Preview {
    ContentView()
}
