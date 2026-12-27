//
//  ConflictResolutionView.swift
//  CameraPhotoImport
//

import SwiftUI

struct ConflictResolutionView: View {
    let conflict: ImportConflict
    let onResolve: (ConflictDecision) -> Void

    @State private var appliesToAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("A different “\(conflict.file.filename)” already exists")
                    .font(.headline)
                Text("Replacing permanently removes the photo in the destination.")
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 16) {
                preview("In Destination", url: conflict.destinationURL)
                preview("From Source", url: conflict.file.sourceURL)
            }

            Toggle("Do this for all remaining conflicts", isOn: $appliesToAll)

            HStack {
                Button("Cancel Import", role: .cancel) { resolve(.cancelImport) }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Replace", role: .destructive) { resolve(.replace) }
                Button("Skip") { resolve(.skip) }
                Button("Keep Both") { resolve(.keepBoth) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
        .interactiveDismissDisabled()
    }

    private func resolve(_ resolution: ConflictResolution) {
        onResolve(ConflictDecision(resolution: resolution, appliesToAll: appliesToAll))
    }

    private func preview(_ title: LocalizedStringKey, url: URL) -> some View {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline.weight(.medium))
            PhotoThumbnail(url: url, size: 240)
                .aspectRatio(3 / 2, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 8))
            Group {
                Text(Int64(values?.fileSize ?? 0), format: .byteCount(style: .file))
                if let date = values?.contentModificationDate {
                    Text("Modified \(date, format: .dateTime)")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
