<p align="center">
  <img src="docs/assets/icon.png" alt="Waltzjotter logo" width="96">
</p>

<h1 align="center">Waltzjotter</h1>

<p align="center">
  <a href="https://github.com/ramitannn/waltzjotter/releases/latest"><img alt="Version 0.1.0" src="https://img.shields.io/badge/version-0.1.0-0a6fd6"></a>
  <a href="https://www.microsoft.com/en-ph/windows"><img alt="Platform: Windows" src="https://img.shields.io/badge/platform-Windows-555"></a>
  <a href="https://flutter.dev/"><img alt="Built with Flutter" src="https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white"></a>
  <a href="https://dart.dev/"><img alt="Dart" src="https://img.shields.io/badge/Dart-3.14-0175C2?logo=dart&logoColor=white"></a>
  <a href="LICENSE.md"><img alt="Licence: PolyForm Noncommercial 1.0.0" src="https://img.shields.io/badge/licence-PolyForm%20Noncommercial-f9d84a"></a>
</p>

<p align="center">
  A pen-first note app for Windows: every page is an infinite canvas, kept in notebooks and sections.
</p>

<p align="center">
  <img src="docs/assets/waltzjotter.gif" alt="The Waltzjotter wordmark being drawn in with pen, pencil, crayon and highlighter" width="720">
</p>

## Why Waltzjotter

Note apps on Windows make you pick one of two things. OneNote keeps notebooks in order, but its pages feel like documents you happen to draw on. Freeform-style whiteboards feel good under a pen, but a pile of boards has no structure to come back to.

Waltzjotter puts the canvas inside the binder. Notebooks hold sections, sections hold pages, and every page is an infinite canvas for handwriting, sticky notes, shapes and pictures. It is built for a pen first: ink follows the tip closely, the palm is ignored, and touch only pans and zooms.

Everything stays on your computer as plain files. There is no account, no cloud and no tracking.

## Features

- **Ink**. pen, marker, highlighter, pencil and crayon, each with its own colour and size; pressure with an adjustable curve, and pen-tip prediction to hide the last bit of lag.
- **Erasing**. the eraser end of the pen always erases; erase whole strokes or only the part you rub out.
- **Objects**. sticky notes, text, shapes and pictures (insert, paste or drop); select anything to move, resize or rotate it, and ink on a sticky note moves with it.
- **Handwriting to text**. select ink and turn it into typed text, using Windows' own handwriting recognition.
- **Drawing aids**. a ruler that strokes snap to, shape snapping, and a dot, square or line grid.
- **Pages**. an A4 sheet guide that the PDF export follows, light and dark paper, and undo and redo for every change.
- **Library**. notebooks, sections and pages with light and dark previews, and search across page titles, text boxes and sticky notes with Ctrl+F (not handwriting).
- **Your files**. autosave a second after you stop, backups you can restore into any library, and a library folder you can move (to OneDrive, for example).
- **Pen and touch**. the barrel button erases, pans or selects (your choice); palm rejection; pinch to zoom.

## Getting started

Waltzjotter runs on Windows 10 and 11. There is no installer yet. Download the .zip from the [latest release](https://github.com/ramitannn/waltzjotter/releases/latest), unzip it and run `Waltzjotter.exe`, or build it from source to test changes.

You need (for test changes):
- [Flutter](https://docs.flutter.dev/get-started/install/windows) 3.50 or later (stable channel)
- Visual Studio 2022 or later with the "Desktop development with C++" workload
- Windows Developer Mode turned on (`start ms-settings:developers`), which the native plugins need

Then:

```bash
git clone https://github.com/ramitannn/waltzjotter.git
cd waltzjotter
flutter pub get
flutter run -d windows
```

Judge ink latency with `flutter run --release -d windows`; debug builds are slower.

Your library is stored in `%APPDATA%\Waltzjotter` unless you move it in Settings > Library folder.

## Pen, touch and mouse

| Input | What it does |
|---|---|
| Pen tip | Draws with the current tool |
| Pen eraser end | Always erases |
| Pen barrel button | Erases, pans or selects (Settings) |
| Touch | Pans with one finger, zooms with two; never draws |
| Mouse | Left button draws, middle button pans, wheel zooms to the cursor |

Waltzjotter was built on an Acer Spin 3 with a Wacom AES pen through Windows Ink. Any Windows Ink pen with pressure should work; tilt is not used.

<details>
<summary><strong>Keyboard shortcuts</strong></summary>

| Key | Action |
|---|---|
| P | Pen |
| M | Marker |
| H | Highlighter |
| N | Pencil |
| C | Crayon |
| E | Eraser |
| V | Select |
| Ctrl+Z | Undo |
| Ctrl+Y / Ctrl+Shift+Z | Redo |
| Ctrl+V | Paste a picture |
| Delete | Delete the selection |
| Esc | Deselect, or stop editing text |
| Ctrl+F | Search (library) |

The "?" button on a page shows this list.

</details>

## Developing

Built with Flutter and Dart for Windows. Each page is a small versioned binary file, and the library index is JSON in a plain folder; there is no server or database. Handwriting recognition is native C++ calling Windows' InkAnalyzer.

| Package | Used for |
|---|---|
| <a href="https://pub.dev/packages/window_manager"><img alt="window_manager 0.7.2" src="https://img.shields.io/badge/window__manager-0.7.2-0175C2?logo=dart&logoColor=white"></a> | Custom title bar |
| <a href="https://pub.dev/packages/nativeapi"><img alt="nativeapi 0.6.3" src="https://img.shields.io/badge/nativeapi-0.6.3-0175C2?logo=dart&logoColor=white"></a> | Native core of the title bar |
| <a href="https://pub.dev/packages/file_selector"><img alt="file_selector 1.1.0" src="https://img.shields.io/badge/file__selector-1.1.0-0175C2?logo=dart&logoColor=white"></a> | Open and save dialogs |
| <a href="https://pub.dev/packages/pasteboard"><img alt="pasteboard 0.6.2" src="https://img.shields.io/badge/pasteboard-0.6.2-0175C2?logo=dart&logoColor=white"></a> | Pasting pictures |
| <a href="https://pub.dev/packages/desktop_drop"><img alt="desktop_drop 0.8.4" src="https://img.shields.io/badge/desktop__drop-0.8.4-0175C2?logo=dart&logoColor=white"></a> | Dropping pictures in |

```bash
flutter test                      # all tests
flutter analyze                   # lint
dart format lib test              # format
flutter build windows --release   # release build
```

Profiling builds, each run as an exe:

```bash
flutter build windows --profile --dart-define=WJ_SYNTHETIC_STROKES=5000 --dart-define=WJ_AUTO_CAMERA=true
                                  # 5,000 strokes and 20 s of pan and zoom; frame stats in %TEMP%\waltzjotter_frames.txt
flutter build windows --profile --dart-define=WJ_BRUSH_SHEET=true
                                  # every brush to %TEMP%\waltzjotter_brushes.png
flutter build windows --profile --dart-define=WJ_HANDWRITING_CHECK=true
                                  # handwriting recognition self-check
```

How the code is laid out:

```
lib/
  core/        app name and version
  domain/      the page model, geometry and undo, in pure Dart
  data/        the library on disk, the page format, backups, handwriting
  ui/          one folder per feature (library, canvas, palette, settings)
               plus core (theme and shared widgets) and dev (profiling tools)
test/          mirrors lib/
windows/       the Windows runner and the native handwriting bridge
docs/          architecture and the current state of work
```

Layers point inward (`ui` -> `data` -> `domain` -> `core`), and every change on a page is an undoable command. Read [docs/architecture.md](docs/architecture.md) for the design.

## Roadmap

- Sync across devices (undecided; storage stays plain files)
- Fill and recolour for shapes and text, and rotation that snaps to angles
- A page list inside the canvas, and PDF export of a whole section

## Licence

[PolyForm Noncommercial 1.0.0](LICENSE.md). You may use, change and share Waltzjotter, including forks, for any noncommercial purpose. Keep the `Required Notice:` line from [LICENSE.md](LICENSE.md) with every copy, so the original author stays credited. Selling it, or any other commercial use, is not allowed. Third-party packages keep their own licences, listed in Settings > About > Open-source licences.
