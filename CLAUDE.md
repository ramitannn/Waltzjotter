# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

# Waltzjotter

Flutter Windows app: Freeform-style infinite canvas pages inside OneNote-style notebooks. Target device: Acer Spin 3 (Wacom AES 1.0 pen, Windows Ink). Local-first, single user.

- Start every session by reading `HANDOFF.md` (current step, decisions, gotchas); update its checklists and session log before ending.
- Plan: `C:\Users\ralph\.claude\plans\hello-let-us-plan-serene-shamir.md` (outside the repo; `HANDOFF.md` is the in-repo source of truth). Architecture and layer rules: `docs/architecture.md`.
- Ask before adding any pub package. Candidates already proposed: Riverpod, Drift, window_manager.
- Git commits: never add a `Co-Authored-By` trailer or any Claude attribution. Commit only when asked.

## Commands

```
dart format lib test                          # run first; lints require trailing commas
flutter analyze                               # must be clean
flutter test                                  # all tests
flutter test test/domain/geometry/stroke_outline_test.dart   # one file
flutter test --name "<substring>"             # one test by name
flutter run -d windows                        # debug
flutter run --release -d windows              # use this to judge ink latency
flutter build windows --release               # required check for input or rendering changes
flutter build windows --profile --dart-define=WJ_SYNTHETIC_STROKES=500 --dart-define=WJ_AUTO_CAMERA=true
                                              # profiling: 500 strokes + 20 s automatic pan/zoom
```

`flutter build windows` sometimes fails with `C1083 ... cpp_client_wrapper\*.cc`; run it again (Flutter tooling race). `LNK1104` means the exe is running.

Run format, analyze and test before calling work done.

## Architecture

Layers point inward: `ui` -> `data` -> `domain` -> `core`. `domain` is pure Dart (no Flutter imports) so the document model, geometry and undo stay unit-testable. Tests mirror `lib/` one to one. Package imports only (`package:waltzjotter/...`). Most `domain` and `data` folders are still empty; see `HANDOFF.md` for which step fills them.

What runs today is `lib/ui/canvas/canvas_view.dart`, set as home in `lib/app/waltzjotter_app.dart`: one unsaved page with pan and zoom. The old diagnostic `lib/ui/dev/pen_spike_view.dart` is no longer reachable. Its drawing pipeline:

- A `Listener` feeds raw `PointerEvent`s to one handler that routes by `PointerDeviceKind`: `stylus` draws with the current tool, `invertedStylus` (eraser end) always erases, `touch` pans and pinch-zooms, `mouse` left-draws, middle-drags to pan and wheel-zooms to the cursor. Trackpad pan and pinch arrive as `PointerPanZoom*` events.
- Palm rejection lives in `PenProximity`: touch, and the mouse events Windows emulates after a pen lift, are ignored while the pen is down or seen within 500 ms.
- `Camera` (`lib/domain/geometry/camera.dart`) is an immutable offset plus scale held in a `ValueNotifier`. Strokes are stored in page coordinates. Tool thickness is in screen pixels and divided by the zoom when a stroke starts, so zooming in writes finer.
- Pressure is normalised from `pressureMin..pressureMax`. Tool settings and the pressure-to-width model (`InkWidths`) live in `lib/ui/canvas/tools/ink_tool.dart`; the palette in `lib/ui/palette/tool_palette.dart` only edits a `ToolSettings` value.
- `InkBuffer` (`lib/ui/canvas/ink_buffer.dart`) owns the strokes, the undo history and two caches: a vector `ui.Picture` of all committed strokes in page coordinates, and an `InkRaster` (`ink_raster.dart`) of that picture rasterised for the current view with a 25% margin. Impeller has no raster cache, so redrawing vectors every frame made pan and zoom stutter; the committed painter draws the raster image instead and transforms it while the camera moves. `setView` retakes it (at half resolution) only when the view leaves its margin or zooms past 1.6x; `settle` (150 ms after the camera stops) retakes it crisp at full resolution. The GPU driver pools freed buffers, so retake size directly drives memory. A new stroke is painted onto the existing raster rather than rebuilding it.
- The live painter repaints only `LiveInk` (stroke in progress, predicted tip, eraser cursor). Both painters repaint via `Listenable`, never via `setState`.
- Undo: `CommandStack` and `Command` in `lib/domain/commands/`. Strokes drawn live and erase gestures are `record`ed after the fact (one erase gesture is one step); Clear is `execute`d. Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z.
- Every stroke is drawn through `strokeOutline` in `lib/domain/geometry/stroke_outline.dart` (streamline smoothing, pressure easing, round caps) and filled as a closed path with quadratic midpoint curves. Never draw raw line segments: pen positions are pixel-snapped and look jagged.

Performance rules: no widget rebuilds on pointer move, cache committed strokes, cull to the viewport. Every canvas edit should become an undoable command once `domain/commands` exists.

## Flutter 3.50 specifics

- Material ships as the `material_ui` package: import `package:material_ui/material_ui.dart`, never `package:flutter/material.dart`.
- `material_ui` does not re-export everything: `PointerDeviceKind` comes from `dart:ui`, `PointerHoverEvent` from `package:flutter/gestures.dart`.

## Pen input constraints

- Pressure arrives as about 1024 levels (Windows Ink normalises it). No tilt, orientation or hover distance on this pen: do not build features that depend on them.
- After the pen lifts, Windows sends emulated `mouse` events. Do not treat them as a real mouse.
- Palms register as touch and would draw. Touch must never ink; it is reserved for pan and zoom.
- The delegated ink trail (native DirectComposition) was built and rejected as laggy and offset. Do not retry it.
- Native files under `windows/` use CRLF line endings; scripted edits must match.
