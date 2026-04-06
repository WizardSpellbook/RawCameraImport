# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Run

Open `CameraPhotoImport.xcodeproj` in Xcode and build/run from there. There is no command-line build script.

To build from the command line:
```
xcodebuild -project CameraPhotoImport.xcodeproj -scheme CameraPhotoImport -configuration Debug build
```

## Project Overview

A macOS SwiftUI application for importing photos from cameras. Currently in early scaffolding stage — the main UI is a placeholder.

**Key settings:**
- macOS deployment target: 26.4
- Bundle ID: `entirium.CameraPhotoImport`
- App sandbox enabled with `ENABLE_USER_SELECTED_FILES = readonly` (user-selected filesystem read access)
- Hardened runtime enabled
- No external Swift Package Manager dependencies

## Architecture

- `CameraPhotoImportApp.swift` — `@main` entry point, single `WindowGroup` containing `ContentView`
- `ContentView.swift` — main window UI (currently placeholder)

Standard SwiftUI + MVVM structure is expected as the app grows. The `readonly` user-selected file entitlement signals the core feature: letting users pick a camera/SD card source and reading photo files from it.
