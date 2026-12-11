# Crate

A small macOS app for compiling FL Studio (.flp) and Logic Pro (.logicx) projects into albums, EPs and singles with cover art.

## Run it
Requires macOS 14+ and Xcode 15+ (or the Command Line Tools).

    cd Crate
    swift run

To get a double-clickable app, open `Package.swift` in Xcode and press Run, or create a new macOS App project in Xcode and drag the three files from `Sources/Crate` into it.

## How it works
- Click **+** to create a release, pick Album / EP / Single, type a title and artist.
- Click or drop an image on the cover square to set cover art.
- Drop `.flp`, `.logicx` or audio files onto the track list (or use **Add Tracks…**). Drag rows to reorder.
- Project files can't be played directly, so Crate attaches the newest audio file whose name starts with the project's name, checking Logic's `Bounces` folder and the project's own folder. If none is found, use **Attach bounce…**. Right-click a track for **Find Latest Bounce** after you re-export.
- The FL Studio / Logic Pro button on each row opens the source project.
- **Export Release…** writes a folder with `cover.jpg` and numbered audio (`01 Title.wav`, …).

Library data and covers are stored in `~/Library/Application Support/Crate`.
