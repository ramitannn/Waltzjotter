# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

# Waltzjotter

Flutter Windows app: Freeform-style infinite canvas pages inside OneNote-style notebooks. Target device: Acer Spin 3 (Wacom AES 1.0 pen, Windows Ink). Local-first, single user.

- Start every session by reading `docs/HANDOFF.md` (current step, decisions, gotchas); update its checklists and session log before ending.
- Plan: `C:\Users\ralph\.claude\plans\hello-let-us-plan-serene-shamir.md` (outside the repo; `docs/HANDOFF.md` is the in-repo source of truth). Architecture and layer rules: `docs/architecture.md`.
- Ask before adding any pub package. Added with approval: `file_selector`, `pasteboard`, `desktop_drop` (pinned at 0.8.x by a constraint: `DropTarget(onDragDone:)`), `window_manager` 0.7.2 with its native core `nativeapi`, `nativeapi_flutter` and `cnativeapi` 0.6.3 (exact pins, as in Marksource; custom title bar). Still only proposed: Riverpod. Storage is plain files by choice; do not add Drift or SQLite.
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
                                              # profiling: open any page for synthetic strokes + 20 s automatic pan/zoom
                                              # (never autosaved);
                                              # frame stats land in %TEMP%\waltzjotter_frames.txt
flutter build windows --profile --dart-define=WJ_BRUSH_SHEET=true
                                              # run the exe: renders every brush to %TEMP%\waltzjotter_brushes.png and exits
flutter build windows --profile --dart-define=WJ_HANDWRITING_CHECK=true
                                              # run the exe: native handwriting recognition on synthetic strokes,
                                              # result in %TEMP%\waltzjotter_handwriting.txt, then exits
```

`flutter build windows` sometimes fails with `C1083 ... cpp_client_wrapper\*.cc`; run it again (Flutter tooling race). `LNK1104` means the exe is running.

Run format, analyze and test before calling work done. `analysis_options.yaml` turns on strict-casts, strict-inference and strict-raw-types, plus lints that `dart format` won't fix for you: `sort_constructors_first`, `directives_ordering`, `prefer_single_quotes`, `avoid_print`, `unawaited_futures`.

## Architecture

Layers point inward: `ui` -> `data` -> `domain` -> `core`. `domain` is pure Dart (no Flutter imports) so the document model, geometry and undo stay unit-testable. Tests mirror `lib/` one to one. Package imports only (`package:waltzjotter/...`). One public class per file, snake_case filenames. `lib/core/` holds only `app_info.dart` (`appName`, `appVersion`; a test keeps the version equal to `pubspec.yaml`). `lib/data/database/` and `integration_test/` are empty placeholders; `data/database` is not an invitation to add a database. `lib/ui/dev/` holds the `WJ_*` dart-define tools, not product code: brush sheet and handwriting check are wired in `main.dart`, synthetic strokes, auto camera and frame stats in `canvas_view.dart`.

Home is `LibraryView` (`lib/ui/library/`), given a `LibraryRepository` by `main`. Storage (`lib/data/repositories/library_repository.dart`) is plain files under `%APPDATA%\Waltzjotter`: `library.json` holds notebooks, sections and page titles (`domain/models/library.dart`), `pages/<id>.wjp` holds each page's `PageCodec` blob, `images/` the pictures, `thumbs/<id>.png` and `thumbs/<id>-dark.png` the library previews on light and dark paper (rendered by `pageThumbnail` when the page's back button is pressed; backups carry only the light one), `settings.json` the app preferences. The library can live elsewhere (Settings, Library folder: `moveLibraryTo` copies it, keeps the original, and the app closes); `settings.json` always stays in `%APPDATA%\Waltzjotter` (`settingsDir`) and its `library` key points at the folder. Preferences stay out of `library.json` so backups never carry them; each is a `ValueNotifier<String>` on `LibraryRepository` made by `_pref` (strings so the data layer stays free of Material): `theme` (the app root, `lib/app/waltzjotter_app.dart`, listens), `grid`, `paletteSide`, `sheets` (A4 guide: portrait, landscape or off) and the pen tuning `pressureCurve`, `penButton`, `prediction` (passed into `CanvasView`). `showSettings` (`lib/ui/settings/settings_dialog.dart`) edits them. Search (`domain/models/library_search.dart`) never opens page files: each `PageInfo.text` in `library.json` caches the page's `PageContent.searchText`, refreshed on save; `fillSearchText` backfills pages saved before search existed, once, on the first query. Backups (`BackupCodec`, `.wjbackup`) pack all of it; import merges with fresh ids and validates everything before writing. Writes are temp-then-rename; unparseable files are renamed `.corrupt-<ms>`, never overwritten. IO is synchronous. `PageScreen` loads one page into a `CanvasView`, autosaves 1 s after `InkBuffer.revision` changes, and exports PDF through `pagePdf` (`ui/canvas/painting/page_render.dart`, rasterised onto A4 sheets at print size on a fixed grid from the page origin, the same grid `_GridPainter` draws as the sheet guide; empty sheets skipped) and the hand-written `PdfWriter`. Widget tests pump `CanvasView` directly or give the repository a temp dir; never let a test touch `%APPDATA%`.

The canvas drawing pipeline (`lib/ui/canvas/canvas_view.dart`):

- A `Listener` feeds raw `PointerEvent`s to one handler that routes by `PointerDeviceKind`: `stylus` draws with the current tool, `invertedStylus` (eraser end) always erases, `touch` pans and pinch-zooms, `mouse` left-draws, middle-drags to pan and wheel-zooms to the cursor. Trackpad pan and pinch arrive as `PointerPanZoom*` events.
- The pen's barrel button is any stylus `buttons` bit other than `kPrimaryButton`. `ToolSettings.penButton` maps it to erase, pan or lasso; a gesture keeps the tool it started with (`_gestureTool`).
- Selection (any objects): selected objects are excluded from the raster and drawn on the live layer, so dragging them is cheap. `InkBuffer.selectionBounds` drives the floating pill (To text for ink, colour dots for a sticky note, Delete) and is null while dragging, so nothing rebuilds per pointer move. The pill must stay clear of the frame handles.
- Canvas keyboard shortcuts are switched off while a text field on the canvas is being edited: they sit nearer the field than Flutter's text-editing keys and would swallow Backspace, Ctrl+Z and Ctrl+V.
- Every child of the canvas view's root `Stack` must be `Positioned`; a non-positioned child sizes the Stack and once collapsed the canvas to 0x0.
- Boxed objects (text, sticky notes, shapes, pictures) are painted by `paintObject` (`ui/canvas/painting/object_painting.dart`) into the same raster as strokes, in page order. Pictures come from the static `CanvasImages` cache, filled through a loader the open page sets. The select tool is `InkTool.lasso`: a press on an object selects and drags it, the frame's handles resize and rotate (`ui/canvas/selection_frame.dart`, previewed on the live layer via `LiveInk.preview`, committed with `InkBuffer.replaceSelection`), and a tap on a selected note or text opens a `TextField` overlay (`InkBuffer.beginEdit` / `endEdit`; new objects are drafts until editing ends).
- Handwriting to text: `Handwriting.recognize` (`data/services/handwriting.dart`) calls Windows' InkAnalyzer in native `windows/runner/handwriting.cpp` (C++/WinRT, worker thread, reply posted back as a window message; the runner builds as C++20). Widget tests mock the `waltzjotter/handwriting` channel. Self-check without the pen: `--dart-define=WJ_HANDWRITING_CHECK=true`, result in `%TEMP%\waltzjotter_handwriting.txt`.
- Ruler (`domain/geometry/ruler.dart`) is in screen coordinates and ignores the camera. `_onRulerPointer` claims touch and left-mouse presses on it before panning or drawing; a drawing stroke that starts within `_snapReach` of an edge has every point projected onto that edge (`_inkPoint`).
- Palm rejection lives in `PenProximity`: touch, and the mouse events Windows emulates after a pen lift, are ignored while the pen is down or seen within 500 ms.
- `Camera` (`lib/domain/geometry/camera.dart`) is an immutable offset plus scale held in a `ValueNotifier`. Strokes are stored in page coordinates. Brush thickness is in page units, so ink is the same size at any zoom (user's choice); the eraser radius stays in screen pixels. `Stroke.unit` (1 / zoom at drawing time) still scales screen-pixel tolerances: smoothing, prediction, speed thinning. Grain size is in page units.
- Pressure is normalised from `pressureMin..pressureMax`, then mapped through the user's `PressureCurve`. Tool settings (tool, per-tool colour and thickness, eraser mode, pressure curve, barrel button) and the pressure-to-width model (`InkWidths`) live in `lib/ui/canvas/tools/ink_tool.dart`; the palette and top bar only edit a `ToolSettings` value. The palette (`lib/ui/palette/`) docks left or right and sits below the top bar (`top: 72`); keep that inset or they overlap on a 720 px window.
- Document model (`lib/domain/models/`): `PageContent` (not `Page`, which clashes with Flutter's navigator `Page`) holds an ordered list of `CanvasObject`s. `CanvasObject` is a sealed library split into `part` files: `Stroke`, plus `BoxedObject` (`TextBlock`, `StickyNote`, `ShapeObj`, `ImageObj`, framed by a rotated `Box`). Colours are ARGB ints, bounds are `Bounds`; no Flutter types. Objects compare by identity. `translate` mutates in place; `transformed` and style changes return copies.
- `Stroke` packs samples into a `Float32List` (x, y, pressure, time ms; `Stroke.stride`). `seal()` trims it; the outline is computed on first use and cached, so off-screen strokes never pay for it. Copies (`withColor`, `transformed`) copy the samples, because `translate` works in place on objects still held by the undo history. Painting lives in `lib/ui/canvas/painting/stroke_painting.dart`, one case per `StrokeBrush`: pen flat, marker blurred halo plus core, highlighter `BlendMode.multiply`, pencil and crayon through the grain shader (`assets/shaders/brush_grain.frag`, loaded in `main` by `BrushShaders`, flat-fill fallback when null, which is always the case in tests). Every `paintStroke` call needs a `PageMap` (page to device pixels of the render target) so grain stays fixed to the page: the raster and the live layer each build their own. Speed thinning and the highlighter's pressure-free width are computed in `Stroke` (domain), not in painting.
- `PageCodec` (`lib/data/services/page_codec.dart`) is the per-page blob: versioned binary, strokes packed (48 bytes + 16 per sample), other objects as JSON, records 8-byte aligned. Pages are persisted, so bump `version` on any layout change and keep reading every older version.
- `InkBuffer` (`lib/ui/canvas/ink_buffer.dart`) owns the page's objects, the undo history and an `InkRaster` (`ink_raster.dart`): committed objects rasterised for the current view with a 25% margin, culled to that area. Impeller has no raster cache, so redrawing vectors every frame made pan and zoom stutter; the committed painter draws the raster image instead and transforms it while the camera moves. `setView` retakes it (at half resolution) only when the view leaves its margin or zooms past 1.6x; `settle` (150 ms after the camera stops) retakes it crisp. A new stroke is painted onto the existing raster; any other change schedules one retake per frame. The GPU driver pools freed buffers, so retake size directly drives memory.
- The live painter repaints only `LiveInk` (stroke in progress, predicted tip, eraser cursor, lasso loop, selection and its resize/rotate preview). Both painters repaint via `Listenable`, never via `setState`.
- Undo: `CommandStack` and `Command` in `lib/domain/commands/`. Commands mutate `PageContent`; `InkBuffer` retakes the raster after every execute, undo and redo. A committed stroke is `record`ed after the fact. A lasso move is `MoveObjects`. Everything else is `EditPage`: an ordered list of `PageOp`s (insert, remove, replace), replayed backwards to undo, so stacking order is exact; factories cover add, remove, clear, replace (style change) and transform (`Similarity`). The partial eraser removes a stroke and inserts its pieces (`eraseCircle` in `lib/domain/geometry/`), all in the same gesture's edit. Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z.
- Every stroke is drawn through `strokeOutline` in `lib/domain/geometry/stroke_outline.dart` (streamline smoothing, pressure easing, round caps) and filled as a closed path with quadratic midpoint curves. Never draw raw line segments: pen positions are pixel-snapped and look jagged.

Look (2026-12-19, ported from Marksource at `C:\Users\ralph\Documents\marksource`, `lib/ui/theme/theme.dart`): macOS-like minimalism. Colours come from `AppChrome` (`ui/core/theme/app_chrome.dart`: rail, page, surface, border, text, muted, faint, accent, highlight, plus `hover`/`selected` grey washes and the yellow `marked` wash). Palette since 2026-12-19 follows the brand wordmark: warm paper, ink text, highlighter yellow for the main button and selected rows (ink text on it, `AppChrome.onHighlight`), blue pen as accent for focus, sizes from `Radii` (6, 8, 12) and `TextSize`; component defaults live in `AppTheme._theme`. Style with these, not literals. On Windows `main` hides the native title bar (`TitleBarStyle.hidden`) and the app root's `MaterialApp.builder` puts `TitleBar` (`ui/core/widgets/title_bar.dart`) above every screen; it sits above the navigator, so nothing in it may use an `Overlay` (no tooltips), and its native calls are guarded so widget tests run without a window. Brand (2026-12-19): drawn from the user's own handwritten strokes. The icon (a nib-style "W" over a highlighter swipe) is `windows/runner/resources/app_icon.ico` (PNG entries, 16-256 px) and `assets/icons/app_icon.png` (title bar); the wordmark and README GIF are in `docs/assets/`. They were rendered by a throwaway harness, not kept in the repo. Floating canvas chrome is `FloatingSurface` (hairline plus one soft shadow, never Material elevation). Canvas paper stays `AppColors.canvas`/`darkCanvas`, separate from the chrome, because thumbnails and PDFs use it.

Accessibility tree: the Windows engine crashes (native, release only) if a semantics node is orphaned in traversal order. That happens when two OverlayPortal owners (a `Tooltip` on a widget without a tap action, a `Slider`) merge into one semantics node; wrap them in `Semantics(container: true)`. `test/ui/semantics_tree_test.dart` guards it. See Gotchas in `docs/HANDOFF.md` for symbolising engine crashes.

Performance rules: no widget rebuilds on pointer move, cache committed strokes, cull to the viewport. Every canvas edit must go through `CommandStack` as a `Command` (usually an `EditPage`).

## Flutter 3.50 specifics

- Material ships as the `material_ui` package: import `package:material_ui/material_ui.dart`, never `package:flutter/material.dart`.
- `material_ui` does not re-export everything: `PointerDeviceKind` comes from `dart:ui`, `PointerHoverEvent` from `package:flutter/gestures.dart`.

## Pen input constraints

- Pressure arrives as about 1024 levels (Windows Ink normalises it). No tilt, orientation or hover distance on this pen: do not build features that depend on them.
- After the pen lifts, Windows sends emulated `mouse` events. Do not treat them as a real mouse.
- Palms register as touch and would draw. Touch must never ink; it is reserved for pan and zoom.
- The delegated ink trail (native DirectComposition) was built and rejected as laggy and offset. Do not retry it.
- Native files under `windows/` use CRLF line endings; scripted edits must match.
