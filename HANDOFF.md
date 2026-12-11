# Handoff

Read this first in every new session, then [CLAUDE.md](CLAUDE.md) and [docs/architecture.md](docs/architecture.md). Update the checklists and the session log before ending a session.

## Where we are

- **Current step:** 0b, delegated ink trail spike (researched, not started). See docs/delegated-ink-trail.md.
- **Last session:** 2026-12-11.
- **State:** `flutter analyze` clean, `flutter test` passes (1 smoke test), Windows debug build succeeds. Git repo initialised, nothing committed yet.

## Project in one paragraph

Waltzjotter is a Windows desktop app built in Flutter. It looks and feels like Apple Freeform (infinite canvas, floating pen palette, realistic pens, sticky notes) and is organised like OneNote (notebooks > sections > pages, each page one canvas). Pen-first on the Acer Spin 3 (Wacom AES 1.0 pen, Windows Ink). Local-first, single user, no accounts or sync in v1. Must feel fast on a modest laptop.

## Decisions made

| Decision | Why |
|---|---|
| Flutter, Windows desktop first; web dropped | User's choice. Native gives better pen input than the browser. |
| Custom canvas engine (`Listener` + own `Matrix4` camera + `CustomPainter`), not `InteractiveViewer` | `InteractiveViewer` caps zoom and its gesture handling competes with pen input. |
| Accept about 1024 pressure levels | Windows Ink normalises pressure to 0-1024 in `POINTER_PEN_INFO`. The pen's 4096 is a hardware spec that Windows Ink does not pass through. |
| Folder layout: Flutter official hybrid (ui by feature, data by type, pure-Dart domain) | Shared document model fits better than per-feature nesting. Reddit was not reachable for research. |
| Undo/redo as a command stack from day one | Retrofitting it later is painful. |
| Flutter's built-in pen input; no `stylet` or FFI plugin | Spike: pressure (1024 levels), eraser end, hover and button all arrive through the standard `PointerEvent`. |
| No tilt-based effects | Tilt and orientation are always 0. The AES 1.0 pen almost certainly has no tilt (it came with AES 2.0). Pencil and highlighter realism comes from pressure, speed and shaders. |
| Palm rejection: ignore touch while a stylus or inverted stylus is hovering or down, plus about 500 ms after it leaves; touch is for pan and zoom only | Spike: palm contact drew strokes, and pen hover reports as `stylus`. |
| Material comes from `package:material_ui` | Flutter 3.50 split Material into its own package. Do not import `package:flutter/material.dart`. |

## Pending approval (do not add without asking the user)

| Package | Purpose |
|---|---|
| Riverpod | State management (fallback: plain `ChangeNotifier`) |
| Drift | SQLite storage for hierarchy and pages |
| window_manager | Title bar, window size memory |
| perfect-freehand Dart port | Pressure-sensitive stroke outlines (verify the package is maintained and check its licence; fallback: port the small MIT algorithm) |

## Checklists

### Step 0: pen spike
- [x] Diagnostic canvas `lib/ui/dev/pen_spike_view.dart` (pressure, levels estimate, tilt, buttons, eraser end, events/s)
- [x] Run `flutter run -d windows` on the Spin 3 (run 1)
- [x] Record device kind reported while writing: `stylus`
- [x] Record estimated pressure levels: 1024
- [x] Session summary added to the panel (run 1 readings were overwritten by mouse emulation)
- [x] Run 2: tilt not reported (hardware limit)
- [x] Run 2: eraser end works; button bits seen (0x7 combined across all devices)
- [x] Run 2: pen hover reports as `stylus` / `invertedStylus`
- [x] Record events/s while writing: about 150 peak while down
- [x] Lag check, debug build: obvious lag vs OneNote
- [x] Spike reworked: cached committed Picture, live-only repaint, throttled stats, prediction toggle, build-mode label
- [ ] Lag check, release build (`build/windows/x64/runner/Release/waltzjotter.exe`), prediction on vs off
- [x] Lag check, release build: better, still noticeably behind OneNote
- [x] Research delegated ink trail: see docs/delegated-ink-trail.md

### Step 0b: delegated ink trail spike (native, windows/runner)
- [ ] `ink_trail.{h,cpp}`: DComp device, ink trail device, topmost target on the Flutter view HWND, visual with trail
- [ ] Subclass view HWND: pen down starts trail, pen update adds coalesced points (`GetPointerPenInfoHistory`) with pressure radius, pen up clears
- [ ] Time-based removal (about 40 ms) for the spike
- [ ] Method channel toggle to compare trail on and off
- [ ] Side-by-side with OneNote; record result below
- [ ] Decide: adopt (Dart-driven removal and clip in step 2) or fall back to prediction only
- [x] Palm on screen while writing: yes, it draws, so palm rejection is needed
- [x] Decide: Flutter built-in input is enough
- [x] Write results into "Spike results" below
- [ ] Optional: confirm which `buttons` bit the barrel button sets (log stylus-only buttons)

### Step 1: scaffold and camera
- [x] `flutter create --platforms=windows --empty`
- [x] Folder structure, strict `analysis_options.yaml`, docs, CLAUDE.md
- [x] `git init`
- [ ] First commit (user to confirm)
- [ ] Camera: `Matrix4` pan/zoom, screen-to-page coordinate conversion
- [ ] Finger pan, pinch zoom, trackpad, mouse wheel zoom to cursor
- [ ] Zoom indicator bottom-left
- [ ] Unit tests for coordinate conversion

### Step 2: pen engine
- [ ] Stylus draws, inverted stylus erases, touch pans (route by `PointerDeviceKind`)
- [ ] Palm rejection: drop touch while pen hovers or is down, plus about 500 ms grace
- [ ] Stroke points in `Float32List` (x, y, pressure, time)
- [ ] Pressure-to-width outlines (perfect-freehand), pressure curve setting
- [ ] Live stroke on its own repaint layer; committed strokes cached in tiles
- [ ] Viewport culling plus spatial index
- [ ] Predictive points for the live stroke
- [ ] Eraser (stroke eraser first, pixel/partial later)
- [ ] Profile mode: 60 fps on a synthetic 5,000-stroke page

### Step 3: document model and undo
- [ ] `domain/models`: Page, CanvasObject (Stroke, TextBlock, StickyNote, ShapeObj, ImageObj)
- [ ] `domain/commands`: add, delete, move, transform, style change; command stack
- [ ] Binary/JSON serialisation with round-trip tests
- [ ] Undo/redo keyboard shortcuts (Ctrl+Z, Ctrl+Y)

### Step 4: palette and brushes
- [ ] Floating draggable palette (right side): pen, marker, highlighter, pencil, crayon, eraser, lasso, ruler
- [ ] Width slider, colour swatches, colour picker, undo/redo buttons
- [ ] Fragment shaders in `assets/shaders/`: pencil grain, crayon texture, marker bleed, highlighter multiply
- [ ] Speed and pressure shape pencil and highlighter strokes (no tilt on this pen)

### Step 5: storage and library
- [ ] Drift schema: notebooks, sections, pages, page content blob
- [ ] Repositories, debounced autosave, lazy page loading
- [ ] OneNote-style sidebar (notebook switcher, section tabs, page list)
- [ ] Freeform-style library grid
- [ ] Replace the pen spike as the home screen; delete `lib/ui/dev/`

### Step 6: canvas objects
- [ ] Sticky notes (pastel colours, shadow, editable text)
- [ ] Text blocks (`EditableText` overlays)
- [ ] Shapes and lines
- [ ] Images (paste, drag and drop, file picker)
- [ ] Select, move, resize, rotate; lasso selection

### Step 7: backup
- [ ] Export all notebooks to one file; import restores everything
- [ ] Page thumbnails generated in an isolate

### Step 8: later
- [ ] Search (titles, then text content)
- [ ] Handwriting-to-text (Windows ink recognition)
- [ ] Shape snapping
- [ ] Dark mode
- [ ] Sync

## Spike results

Run 1 showed only the last event, and Windows' mouse emulation after the pen lifts overwrote the readings. Run 2 used the session summary.

| Reading | Value |
|---|---|
| Device kind while writing | `stylus` |
| Pressure | 0 .. 1024, 1024 levels (Windows Ink normalised) |
| Eraser end | Works, reported as `invertedStylus` |
| Pen hover | Reported as `stylus` and `invertedStylus` (plus `mouse` emulation after lift) |
| Hover distance | Not reported (always 0) |
| Buttons | 0x7 seen across all devices; barrel bit not isolated yet |
| Tilt and orientation | Not reported (always 0); AES 1.0 limit |
| Events/s while down | About 150 peak |
| Palm touches | Draw strokes, so palm rejection is needed |
| Visible lag | Debug: obvious. Release with prediction: better, still noticeably behind OneNote. Next: delegated ink trail spike. |
| Decision | Flutter's built-in input. No `stylet`, no FFI. |

## Gotchas

- Never judge ink latency in a debug build. Use `flutter run --release -d windows` or the release exe.
- OneNote draws ink through Windows Ink's low-latency path (rendered outside the app's frame loop, with prediction). Flutter goes input, then frame, then compositor, so it will trail by a frame or two unless we add prediction or a delegated ink trail.

- `PointerDeviceKind` is not exported by `material_ui`; import it from `dart:ui`.
- Flutter's Windows stylus support (flutter#165323) is recent, but works on Flutter 3.50.1 with this pen, eraser end included.
- After the pen lifts, Windows sends `mouse` events. Do not treat those as a real mouse for tool switching; ignore mouse events for a short window after stylus activity.
- `PointerHoverEvent` is not exported by `material_ui`; import it from `package:flutter/gestures.dart`.
- The plan file lives outside the repo at `C:\Users\ralph\.claude\plans\hello-let-us-plan-serene-shamir.md`. This handoff is the in-repo source of truth.
- Run `dart format lib test` before analysing; the lints require trailing commas.

## Session log

- **2026-12-11:** Planned the app (React was considered, then switched to Flutter for Windows). Scaffolded the project, set up the folder structure, lints and docs, and built the pen spike. Ran the pen spike twice on the Spin 3: pressure, eraser end and hover work; no tilt; palms draw. Decided on Flutter's built-in input. Next: confirm lag, first commit, then step 1 camera.
- **2026-12-11 (later):** Release build still lags OneNote. Researched the Windows 11 delegated ink trail (DirectComposition): workable via our own topmost DComp target on the Flutter view HWND. Next: native spike 0b.
