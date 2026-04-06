# RAW Camera Import

A minimal macOS app for importing RAW photos from a camera or SD card, automatically organising them by date using EXIF metadata.

## Features

- **Scan & select** — scan a source folder and choose exactly which files to import via a checklist
- **EXIF-based organisation** — files are copied to `destination/YYYY/YYYY-MM-DD/filename.ext` using the capture date embedded in each photo
- **Conflict handling** — if a file already exists at the destination, choose to Replace, Replace All, Skip, or Skip All
- **Recent folders** — source and destination selections are remembered across launches for quick access
- **Progress tracking** — a live progress bar shows copy status with the current filename

## Supported RAW Formats

CR2, CR3, NEF, ARW, DNG, RAF, ORF, RW2, PEF, SRW, IIQ, 3FR, RWL, NRW, MEF, X3F

## Requirements

- macOS 26.4 or later
- Xcode 26.4 (to build from source)

## Building

Open `CameraPhotoImport.xcodeproj` in Xcode and press **⌘R** to run, or **Product → Archive** to build a release package.

## Usage

1. Choose a **source** folder (camera card or any folder containing RAW files)
2. Choose a **destination** folder where photos will be organised
3. Click **Scan** to discover RAW files
4. Deselect any files you don't want to import
5. Click **Import** and confirm

Photos are copied (not moved) and organised as:

```
destination/
  2024/
    2024-11-03/
      IMG_0001.CR3
      IMG_0002.CR3
    2024-11-04/
      IMG_0042.CR3
```

## License

MIT
