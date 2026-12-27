//
//  PhotoThumbnail.swift
//  CameraPhotoImport
//

import ImageIO
import SwiftUI

/// Shows a photo's thumbnail, loaded in the background and cancelled when the view goes away.
struct PhotoThumbnail: View {
    let url: URL
    var size: CGFloat = 200

    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?
    @State private var didFail = false

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: didFail ? "photo.badge.exclamationmark" : "photo")
                    .font(.title)
                    .foregroundStyle(.tertiary)
            }
        }
        .task(id: url) {
            didFail = false
            let loaded = await ThumbnailLoader.shared.thumbnail(for: url, maxPixelSize: Int(size * displayScale))
            guard !Task.isCancelled else { return }
            image = loaded
            didFail = loaded == nil
        }
        .accessibilityHidden(true)
    }
}

/// Decodes thumbnails one at a time, off the main actor. Requests cancelled while waiting (for example
/// because their cell scrolled away) are dropped without touching the file.
///
/// ImageIO is used rather than QLThumbnailGenerator, which returned black images for DNG files without an
/// embedded preview (seen on macOS 27.2).
private actor ThumbnailLoader {
    static let shared = ThumbnailLoader()

    private let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 400
        return cache
    }()

    func thumbnail(for url: URL, maxPixelSize: Int) -> CGImage? {
        guard !Task.isCancelled else { return nil }

        // The modification date keeps a replaced file from showing its old picture.
        let modified = try? FileManager.default
            .attributesOfItem(atPath: url.path(percentEncoded: false))[.modificationDate] as? Date
        let key = "\(url.path)|\(maxPixelSize)|\(modified?.timeIntervalSince1970 ?? 0)" as NSString
        if let cached = cache.object(forKey: key) { return cached }

        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        // Uses the preview embedded by the camera, and only develops the RAW data when there is none.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        let image = autoreleasepool { () -> CGImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        if let image { cache.setObject(image, forKey: key) }
        return image
    }
}
