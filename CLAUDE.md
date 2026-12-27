# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Run

Open `CameraPhotoImport.xcodeproj` in Xcode and build/run from there. There is no command-line build script.

To build from the command line:
```
xcodebuild -project CameraPhotoImport.xcodeproj -scheme CameraPhotoImport -configuration Debug build
```

## Project Overview

A macOS SwiftUI app that copies RAW photos from a camera card or folder into `destination/YYYY/YYYY-MM-DD/`, based on EXIF capture date. Photos are copied, never moved.

**Key settings:**
- macOS deployment target: 26.4
- Bundle ID: `entirium.RAWCameraImport`
- Swift 6 language mode with default `MainActor` isolation; code that runs off the main actor is marked `nonisolated` / `@concurrent`
- App sandbox with `ENABLE_USER_SELECTED_FILES = readwrite`; folders are remembered through security-scoped bookmarks
- Hardened runtime enabled
- No external dependencies; there is no test target

## Architecture

- `CameraPhotoImportApp.swift` — `@main` entry point, single window, menu commands, quit confirmation during an import
- `ImportViewModel.swift` — all UI state: folders, scan, selection, import, conflict prompts
- `PhotoScanner.swift` — finds RAW files and reads their EXIF date
- `PhotoImporter.swift` — copies files; owns naming, duplicate detection and conflict rules
- `RecentFolders.swift` — bookmark persistence
- `ContentView.swift`, `FolderPicker.swift`, `PhotoGridView.swift`, `PhotoThumbnail.swift`, `ConflictResolutionView.swift` — UI

## Rules to preserve

- Never write directly to a photo's final name: copy to a temporary file, then rename. Never delete an existing photo before its replacement is fully copied.
- "Replace" must not touch files written in the same run or files that are themselves being imported.
- EXIF dates are camera wall-clock time; do not apply the EXIF UTC offset.
- Thumbnails use ImageIO: `QLThumbnailGenerator` returned black images for DNG files without an embedded preview (seen on macOS 27.2).
- Photos protected in-camera can arrive locked (`uchg`); unlock the temporary copy before renaming it.
