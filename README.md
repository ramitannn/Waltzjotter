# Waltzjotter

A Freeform-style note-taking app for Windows with OneNote-style organisation: notebooks contain sections, sections contain pages, and every page is an infinite canvas for handwriting, sticky notes, shapes and images. Built in Flutter, local-first, pen-first.

## Run

```
flutter run -d windows
flutter test
flutter analyze
```

## Layout

See [docs/architecture.md](docs/architecture.md) for the folder structure and layer rules.

## Status

Step 0: pen spike. The app currently opens a diagnostic canvas (`lib/ui/dev/pen_spike_view.dart`) that reports what the pen sends: pressure, tilt, buttons, eraser end and event rate.
