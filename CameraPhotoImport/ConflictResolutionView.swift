//
//  ConflictResolutionView.swift
//  CameraPhotoImport
//

import SwiftUI

struct ConflictResolutionView: View {
    let conflict: ImportConflict
    let onResolve: (ConflictResolution) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("File Already Exists")
                .font(.headline)

            VStack(alignment: .leading, spacing: 4) {
                Text(conflict.file.filename)
                    .fontWeight(.medium)
                Text(conflict.destinationURL.path(percentEncoded: false))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Text("A file with this name already exists at the destination. What would you like to do?")
                .foregroundStyle(.secondary)

            Divider()

            HStack(spacing: 8) {
                Button("Skip") { onResolve(.skip) }
                    .keyboardShortcut(.cancelAction)
                Button("Skip All") { onResolve(.skipAll) }
                Spacer()
                Button("Replace") { onResolve(.replace) }
                    .buttonStyle(.borderedProminent)
                Button("Replace All") { onResolve(.replaceAll) }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
            }
        }
        .padding(24)
        .frame(minWidth: 420)
    }
}
