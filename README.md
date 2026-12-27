# RAW Camera Import

A minimal macOS app for importing RAW photos from a camera or SD card, automatically organising them by date using EXIF metadata.

## Features

- **Visual selection** — thumbnails grouped by capture day; pick single photos or whole days
- **EXIF-based organisation** — files are copied to `destination/YYYY/YYYY-MM-DD/filename.ext` using the capture date embedded in each photo. Photos without one use the file's modification date and are marked in the grid
- **Safe conflict handling** — compare both photos side by side, then Keep Both, Replace or Skip, for one file or all remaining conflicts
- **Repeat imports** — photos that are already in the destination are recognised and skipped
- **Recent folders** — recent folders are remembered, and the last destination is selected at launch
- **Drag and drop** — drop a folder on the source or destination

## Supported RAW Formats

CR2, CR3, NEF, ARW, DNG, RAF, ORF, RW2, PEF, SRW, IIQ, 3FR, RWL, NRW, MEF, X3F

## Requirements

- macOS 26.4 or later
- Xcode 26.4 (to build from source)

## Building

Open `CameraPhotoImport.xcodeproj` in Xcode and press **⌘R** to run, or **Product → Archive** to build a release package.

## Usage

1. Choose a **source** folder (camera card or any folder containing RAW files); it is scanned right away
2. Choose a **destination** folder where photos will be organised
3. Deselect any photos you don't want to import
4. Click **Import** and confirm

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
