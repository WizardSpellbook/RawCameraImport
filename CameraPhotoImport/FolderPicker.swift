//
//  FolderPicker.swift
//  CameraPhotoImport
//

import SwiftUI

/// A card showing the chosen folder. Click to browse or pick a recent folder, or drop a folder on it.
struct FolderPicker: View {
    let title: LocalizedStringKey
    let placeholder: LocalizedStringKey
    let systemImage: String
    let url: URL?
    let recents: [URL]
    let onBrowse: () -> Void
    let onSelect: (URL) -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isTargeted = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let url {
                    Text(FileManager.default.displayName(atPath: url.path))
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text(placeholder)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Menu("Choose…") {
                if !recents.isEmpty {
                    Section("Recent") {
                        ForEach(recents, id: \.self) { recent in
                            Button(FileManager.default.displayName(atPath: recent.path)) { onSelect(recent) }
                                .help(recent.path(percentEncoded: false))
                        }
                    }
                }
            } primaryAction: {
                onBrowse()
            }
            .fixedSize()
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isTargeted ? Color.accentColor : .clear, lineWidth: 2)
        }
        .help(url?.path(percentEncoded: false) ?? "")
        .dropDestination(for: URL.self) { urls, _ in
            guard isEnabled, let folder = urls.first(where: \.hasDirectoryPath) else { return false }
            onSelect(folder)
            return true
        } isTargeted: {
            isTargeted = $0 && isEnabled
        }
    }
}
