//
//  PhotoGridView.swift
//  CameraPhotoImport
//

import SwiftUI

struct PhotoGridView: View {
    let viewModel: ImportViewModel

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12, pinnedViews: .sectionHeaders) {
                ForEach(viewModel.days) { day in
                    Section {
                        ForEach(day.photos) { photo in
                            PhotoCell(photo: photo, isSelected: viewModel.selectedIDs.contains(photo.id)) {
                                viewModel.toggle(photo)
                            }
                        }
                    } header: {
                        header(for: day)
                    }
                }
            }
            .padding([.horizontal, .bottom], 16)
        }
    }

    private func header(for day: PhotoDay) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(day.date, format: .dateTime.weekday(.wide).day().month(.wide).year())
                .font(.headline)
            Text("^[\(day.photos.count) photo](inflect: true)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Button(viewModel.isFullySelected(day) ? "Deselect Day" : "Select Day") {
                viewModel.toggle(day)
            }
            .buttonStyle(.link)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .background(.background)
        .padding(.horizontal, -16)
    }
}

private struct PhotoCell: View {
    let photo: PhotoFile
    let isSelected: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            VStack(alignment: .leading, spacing: 6) {
                PhotoThumbnail(url: photo.sourceURL)
                    .aspectRatio(3 / 2, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 8))
                    .opacity(isSelected ? 1 : 0.45)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
                    }
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(.white, isSelected ? Color.accentColor : .white)
                            .shadow(radius: 2)
                            .padding(6)
                    }

                VStack(alignment: .leading, spacing: 1) {
                    Text(photo.filename)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    HStack(spacing: 4) {
                        Text(photo.captureDate, format: .dateTime.hour().minute())
                        Text("·")
                        Text(photo.fileSize, format: .byteCount(style: .file))
                        if photo.isDateEstimated {
                            Image(systemName: "calendar.badge.exclamationmark")
                                .foregroundStyle(.orange)
                                .accessibilityLabel("Date estimated")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(photo.isDateEstimated
              ? "No capture date found; using the file's modification date"
              : photo.sourceURL.path(percentEncoded: false))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .contextMenu {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([photo.sourceURL])
            }
        }
    }
}
