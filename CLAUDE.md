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
flutter build windows --profile --dart-define=WJ_SYNTHETIC_STROKES=5000 --dart-define=WJ_AUTO_CAMERA=true
                                              # profiling: synthetic strokes + 20 s automatic pan/zoom;
                                              # frame stats land in %TEMP%\waltzjotter_frames.txt
flutter build windows --profile --dart-define=WJ_BRUSH_SHEET=true
                                              # run the exe: renders every brush to %TEMP%\waltzjotter_brushes.png and exits
```

`flutter build windows` sometimes fails with `C1083 ... cpp_client_wrapper\*.cc`; run it again (Flutter tooling race). `LNK1104` means the exe is running.

Run format, analyze and test before calling work done. `analysis_options.yaml` turns on strict-casts, strict-inference and strict-raw-types, plus lints that `dart format` won't fix for you: `sort_constructors_first`, `directives_ordering`, `prefer_single_quotes`, `avoid_print`, `unawaited_futures`.

## Architecture

Layers point inward: `ui` -> `data` -> `domain` -> `core`. `domain` is pure Dart (no Flutter imports) so the document model, geometry and undo stay unit-testable. Tests mirror `lib/` one to one. Package imports only (`package:waltzjotter/...`). `data/database` and `data/repositories` are still empty (step 5); see `HANDOFF.md`.

What runs today is `lib/ui/canvas/canvas_view.dart`, set as home in `lib/app/waltzjotter_app.dart`: one unsaved page with pan and zoom. The old diagnostic `lib/ui/dev/pen_spike_view.dart` is no longer reachable. Its drawing pipeline:

- A `Listener` feeds raw `PointerEvent`s to one handler that routes by `PointerDeviceKind`: `stylus` draws with the current tool, `invertedStylus` (eraser end) always erases, `touch` pans and pinch-zooms, `mouse` left-draws, middle-drags to pan and wheel-zooms to the cursor. Trackpad pan and pinch arrive as `PointerPanZoom*` events.
- The pen's barrel button is any stylus `buttons` bit other than `kPrimaryButton`. `ToolSettings.penButton` maps it to erase, pan or lasso; a gesture keeps the tool it started with (`_gestureTool`).
- Lasso selection: selected strokes are excluded from the raster and drawn on the live layer, so dragging them is cheap. `InkBuffer.selectionBounds` drives the floating Delete pill and is null while dragging, so nothing rebuilds per pointer move.
- Every child of the canvas view's root `Stack` must be `Positioned`; a non-positioned child sizes the Stack and once collapsed the canvas to 0x0.
- Palm rejection lives in `PenProximity`: touch, and the mouse events Windows emulates after a pen lift, are ignored while the pen is down or seen within 500 ms.
- `Camera` (`lib/domain/geometry/camera.dart`) is an immutable offset plus scale held in a `ValueNotifier`. Strokes are stored in page coordinates. Tool thickness is in screen pixels and divided by the zoom when a stroke starts, so zooming in writes finer.
- Pressure is normalised from `pressureMin..pressureMax`, then mapped through the user's `PressureCurve`. Tool settings (tool, per-tool colour and thickness, eraser mode, pressure curve, barrel button) and the pressure-to-width model (`InkWidths`) live in `lib/ui/canvas/tools/ink_tool.dart`; the palette and top bar only edit a `ToolSettings` value. The palette (`lib/ui/palette/`) docks left or right and sits below the top bar (`top: 72`); keep that inset or they overlap on a 720 px window.
- Document model (`lib/domain/models/`): `PageContent` (not `Page`, which clashes with Flutter's navigator `Page`) holds an ordered list of `CanvasObject`s. `CanvasObject` is a sealed library split into `part` files: `Stroke`, plus `BoxedObject` (`TextBlock`, `StickyNote`, `ShapeObj`, `ImageObj`, framed by a rotated `Box`). Colours are ARGB ints, bounds are `Bounds`; no Flutter types. Objects compare by identity. `translate` mutates in place; `transformed` and style changes return copies.
- `Stroke` packs samples into a `Float32List` (x, y, pressure, time ms; `Stroke.stride`). `seal()` trims it; the outline is computed on first use and cached, so off-screen strokes never pay for it. Copies (`withColor`, `transformed`) copy the samples, because `translate` works in place on objects still held by the undo history. Painting lives in `lib/ui/canvas/painting/stroke_painting.dart`, one case per `StrokeBrush`: pen flat, marker blurred halo plus core, highlighter `BlendMode.multiply`, pencil and crayon through the grain shader (`assets/shaders/brush_grain.frag`, loaded in `main` by `BrushShaders`, flat-fill fallback when null, which is always the case in tests). Every `paintStroke` call needs a `PageMap` (page to device pixels of the render target) so grain stays fixed to the page: the raster and the live layer each build their own. Speed thinning and the highlighter's pressure-free width are computed in `Stroke` (domain), not in painting.
- `PageCodec` (`lib/data/services/page_codec.dart`) is the per-page blob: versioned binary, strokes packed (48 bytes + 16 per sample), other objects as JSON, records 8-byte aligned. Bump `version` on any layout change and keep reading old versions once step 5 persists pages.
- `InkBuffer` (`lib/ui/canvas/ink_buffer.dart`) owns the strokes, the undo history and an `InkRaster` (`ink_raster.dart`): committed strokes rasterised for the current view with a 25% margin, culled to that area. Impeller has no raster cache, so redrawing vectors every frame made pan and zoom stutter; the committed painter draws the raster image instead and transforms it while the camera moves. `setView` retakes it (at half resolution) only when the view leaves its margin or zooms past 1.6x; `settle` (150 ms after the camera stops) retakes it crisp. A new stroke is painted onto the existing raster; any other change schedules one retake per frame. The GPU driver pools freed buffers, so retake size directly drives memory.
- The live painter repaints only `LiveInk` (stroke in progress, predicted tip, eraser cursor). Both painters repaint via `Listenable`, never via `setState`.
- Undo: `CommandStack` and `Command` in `lib/domain/commands/`. Commands mutate `PageContent`; `InkBuffer` retakes the raster after every execute, undo and redo. A committed stroke is `record`ed after the fact. A lasso move is `MoveObjects`. Everything else is `EditPage`: an ordered list of `PageOp`s (insert, remove, replace), replayed backwards to undo, so stacking order is exact; factories cover add, remove, clear, replace (style change) and transform (`Similarity`). The partial eraser removes a stroke and inserts its pieces (`eraseCircle` in `lib/domain/geometry/`), all in the same gesture's edit. Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z.
- Every stroke is drawn through `strokeOutline` in `lib/domain/geometry/stroke_outline.dart` (streamline smoothing, pressure easing, round caps) and filled as a closed path with quadratic midpoint curves. Never draw raw line segments: pen positions are pixel-snapped and look jagged.

Accessibility tree: the Windows engine crashes (native, release only) if a semantics node is orphaned in traversal order. That happens when two OverlayPortal owners (a `Tooltip` on a widget without a tap action, a `Slider`) merge into one semantics node; wrap them in `Semantics(container: true)`. `test/ui/semantics_tree_test.dart` guards it. See Gotchas in `HANDOFF.md` for symbolising engine crashes.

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
