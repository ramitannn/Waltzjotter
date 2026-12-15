# Handoff

Read this first in every new session, then [CLAUDE.md](CLAUDE.md) and [docs/architecture.md](docs/architecture.md). Update the checklists and the session log before ending a session.

## Where we are

- **Current step:** step 8 done (sync is out of scope for v1). Settings dialog and library polish committed after shape snapping and dark mode. Next: user's call; see Known gaps for candidates.
- **Last session:** 2026-12-15.
- **State:** `flutter analyze` clean, `flutter test` passes (168 tests). Windows release build succeeds.
- **Git:** branch `main`, remote `origin` = https://github.com/ramitannn/Waltzjotter.git. `origin/main` is at `8391403`; `1294cd4` (search), `b46b62f` (handwriting) and the shape snapping / dark mode commit are not pushed. The user pushes (`git push`). Commits: `575112c` scaffold and pen spike, `a60f422` tools and palette, `25176ba` smooth stroke outlines, `2a9cf03` camera, raster cache, undo/redo, `acb7e30` step 2 (pen engine, partial eraser, barrel button, lasso), `42ba741` step 3 (document model, commands, page codec), `2335399` step 4 (brushes, palette, colour picker, accessibility crash fix), `4cb25ed` steps 4b and 5 (ruler, plain-file library, autosave, PDF), `645dead` step 6 (canvas objects), `8391403` step 7 (backup, thumbnails), `1294cd4` search, `b46b62f` handwriting, then shape snapping and dark mode.
- **What runs today:** `lib/ui/library/library_view.dart` is the home screen: notebook switcher, search box (Ctrl+F) and sections in a sidebar, Settings at its foot (theme, back up, restore), and a grid of the section's pages with thumbnails (search results replace the grid while a query is typed). Opening a page shows `PageScreen` (`lib/ui/library/page_screen.dart`): the canvas plus a header with back, rename and Export as PDF. Pages autosave to `%APPDATA%\Waltzjotter` 1 s after the last edit. The top bar has an Insert menu (sticky note, text, rectangle, ellipse, line, arrow, picture), the ruler, and the tune menu. Ctrl+V pastes a picture; pictures can be dropped from Explorer. The select (lasso) tool picks objects by press or loop, drags them, resizes from the bottom-right handle, rotates from the knob above, and a tap on a selected note or text edits it. A selection containing ink offers To text on its pill (Windows handwriting recognition). The canvas also has pen, marker, highlighter, pencil and crayon, stroke and partial eraser, lasso, swatches plus a custom colour picker, per-tool colour and thickness, pressure curve and barrel button (tune menu), prediction, pan and zoom, a zoom indicator, and undo/redo (in the dockable palette, Ctrl+Z / Ctrl+Y). The pen spike is deleted; `lib/ui/dev/` keeps the profiling, brush sheet and handwriting check tools.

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
| No delegated ink trail | Built and tested on the Spin 3 (step 0b): laggy and offset from the real ink. Removed. Latency work stays in Dart: cached committed strokes, live-only repaint, prediction. Research kept in docs/delegated-ink-trail.md. |
| Flutter's built-in pen input; no `stylet` or FFI plugin | Spike: pressure (1024 levels), eraser end, hover and button all arrive through the standard `PointerEvent`. |
| No tilt-based effects | Tilt and orientation are always 0. The AES 1.0 pen almost certainly has no tilt (it came with AES 2.0). Pencil and highlighter realism comes from pressure, speed and shaders. |
| Palm rejection: ignore touch while a stylus or inverted stylus is hovering or down, plus about 500 ms after it leaves; touch is for pan and zoom only | Spike: palm contact drew strokes, and pen hover reports as `stylus`. |
| Brush thickness is in page units: ink is the same size on the page whatever the zoom (user's choice, 2026-12-14, replacing screen-constant width). Eraser stays screen-sized. Grain size is page units too | User found width changing with zoom confusing. `Stroke.unit` still records 1 / zoom for screen-pixel tolerances (smoothing, prediction, speed thinning) |
| Committed ink is drawn from a cached raster image (`InkRaster`), not vectors, and re-rasterised crisp after the camera settles | Impeller re-renders every path every frame (no raster cache), so vector redraws made pan and zoom stutter as the page grew. Trade-off: slightly soft while zooming. Tiles in step 2 can replace it for very large pages. |
| Raster margin 25% per side; retakes while moving at half resolution, full resolution on settle | Measured (500 strokes, 20 s auto pan/zoom, profile build): with a 50% margin and full-res retakes, private memory reached about 440 MB and held 388 MB after motion, because the GPU driver pools every freed buffer. Now about 265 MB moving, 277 MB settled. Empty page floor is about 146 MB working set (Flutter + Impeller/ANGLE). |
| Tiles deferred; keep the single `InkRaster` | Measured on 5,000 strokes: steady state well inside budget (p90 4.1 ms); only 1.6% of frames slow, all retakes during continuous 60%-350% zoom swings. Tiles that survive zoom need multi-resolution levels (map-style), a large change for that margin. Revisit if real pages hitch. |
| Partial eraser cuts at the centre line widened by the stroke's average half width | Cut ends land on the eraser rim; a round cap then fills to the rim. Pieces keep the parent's pencil shade. |
| Mouse wheel zooms to the cursor; middle-drag pans | Plan called for wheel zoom. Trackpad two-finger scroll still pans. |
| Page blob: versioned binary, strokes as raw f32 samples (16 bytes each, time channel kept), other objects as JSON | Raw floats are exact and decode with one copy. About 1.2 MB for a dense 500-stroke page. If pages grow large, v2 can delta-encode and quantise samples (roughly 3-4x smaller). Pages are saved since step 5: any layout change must bump `PageCodec.version` and keep reading v1. |
| No object ids yet | Undo and selection use object identity. Add ids when something needs stable references (sync, links, thumbnails per object). |
| `translate` mutates in place; restyle and transform swap in copies | Drags stay cheap and selections keep their objects. Copies make undo exact with no float drift. Copies must never share sample buffers with the original. |
| Brush shaders take a page-to-device map (`PageMap`) so grain is fixed to the page; grain size is in page units (since brush widths became page units) | Grain never swims during pan or after a raster retake, and a stroke looks the same whatever zoom it was written at. |
| Highlighter multiply only applies once committed | The live layer is its own transparent layer, so a highlighter in progress shows as a plain tint and darkens nothing until it lands in the raster. Fix later only if it bothers the user (would need drawing the live highlighter into the committed layer). |
| Shaders load before `runApp`; painting falls back to flat fills if one is missing | Widget tests never load shaders, and a driver that cannot compile one still gets usable ink. |
| Storage is plain files, no database (user's choice, 2026-12-14): `library.json` index plus `pages/<id>.wjp` blobs under `%APPDATA%\Waltzjotter` | No package, no codegen. Writes go to `.tmp` then rename, so a crash never half-writes a file; files that fail to parse are renamed `.corrupt-<ms>`, never overwritten. Sync IO on the UI thread: fine at current page sizes. Search keeps each page's typed text in the index (see below). |
| PDF export is hand-written (`PdfWriter`), one page per canvas page, rendered as one image (3 px per unit, max 6000 px side) cropped to the content, saved where the user picks (Save As dialog via `file_selector`) | No PDF package. Keeps every brush look (grain, blur, multiply). Trade-off: not vector, no text layer, one canvas page per export |
| Ruler is screen-fixed (stays put while the page pans and zooms); touch or left mouse on it moves it, two fingers turn it, angle snaps to 15 degree steps within 2 degrees | Freeform/Apple Notes behaviour. Pen on or within 24 px of an edge draws straight along it, ink offset by half its width so it sits beside the edge. Mouse cannot turn it |
| Packages for pictures: `file_selector` (picker, and the PDF Save As dialog), `pasteboard` (Ctrl+V picture), `desktop_drop` (drop files) | User approved 2026-12-14. `desktop_drop` resolved to 0.8.4, not 0.9.x (a dependency constraint): its API is `DropTarget(onDragDone:)`. `pasteboard` gives BMP on Windows, so pasted pictures are re-encoded to PNG before saving |
| Pictures are stored once under `images/<id>.<ext>` and decoded into the static `CanvasImages` cache (cleared when a page closes) | Pages stay small. An image that is not decoded yet paints as a grey box and the raster retakes when it arrives. No clean-up of pictures no page uses yet |
| Objects are painted into the same raster as ink, in page order (`paintObject`); text is edited in a `TextField` overlay that follows the camera, and the object is hidden from the raster meanwhile | One render path keeps stacking order exact and pan/zoom cost flat. New text and sticky notes are drafts until editing ends, so cancelling leaves no undo step; empty text is dropped |
| Resize: one boxed object resizes its own box (pictures keep their aspect, text and lines change width only); anything else scales uniformly. Rotate turns about the frame centre. Both commit as one `EditPage.replace` | `Similarity` stays uniform, so strokes keep their look. No angle snapping on object rotation yet |
| Backup is one `.wjbackup` file (own format: named files, gzipped; `BackupCodec`), no package. Import adds the backup's notebooks beside the current ones with fresh ids | Never overwrites anything, so a wrong file or a second import costs a duplicate, not data. Everything is validated (index, every page blob, picture formats) before anything is written. Built in memory and on the UI thread: fine for a personal library, stream it if it grows large |
| Thumbnails render on the main isolate when the page's back button is pressed (only if edited or missing), 480 px max, stored as `thumbs/<id>.png` | Pushback on the plan: Flutter cannot draw (PictureRecorder, toImage) in a background isolate. The render is small and PNG encoding runs in the engine off the UI thread. Pages left by closing the app keep their old preview until next opened and left |
| Search reads only `library.json`: each page's typed text (`PageContent.searchText`: text blocks and sticky notes) is stored there on every save. Pages saved before search are read once on the first search (`fillSearchText`) | In-memory and instant, never opens ink-heavy page files. Handwriting is not searchable (it is only converted on request). Every word must match (title or text, any case); title hits first |
| Handwriting recognition is Windows' `InkAnalyzer` (user's choice over the Tablet PC API and cloud OCR), called from native C++/WinRT in `windows/runner/handwriting.cpp` over the `waltzjotter/handwriting` method channel. No package | Offline and free; uses the handwriting languages installed in Windows. A spike (`WJ_HANDWRITING_CHECK`) proved it runs in this Win32 app. Analysis runs on a worker thread (MTA) because WinRT must not block the UI thread; the reply is posted back to the window as `WM_APP + 0x57`. The runner now builds as C++20 (C++/WinRT coroutines). Strokes are sent at the size they were written on screen, as x, y, pressure, ms per point; every stroke is marked Writing |
| Handwriting is converted only on request: select ink, "To text" on the pill. The text block takes the ink's place, colour and roughly its size, in one undo step | User's choice; handwriting is not indexed for search |
| Shape snapping: hold still 0.5 s (4 px slop) before lifting; result is a clean stroke, not a shape object (user's choice) | Same gesture as Freeform. Keeps the brush look and the partial eraser. Draw and snap are one undo step. Ruler-snapped strokes never shape-snap. Risk: a large letter (over 24 px) held still while writing can snap |
| Dark mode follows Windows (user chose chrome plus dark paper) | Ink colours are stored as drawn; only display changes, so PDF export stays on white (thumbnails get a dark copy, see below). Sticky notes keep their pastel paper and dark text |
| Settings is a dialog from the library sidebar's foot (Appearance: System, Light, Dark; Library: back up, restore, sync coming soon). The theme choice lives in `settings.json` via `LibraryRepository.theme` (a `ValueNotifier<String>` the app root listens to) | Kept out of `library.json` so backups never carry preferences. Strings, not `ThemeMode`, so the data layer stays free of Material |
| Library previews come in two: `thumbs/<id>.png` (light) and `thumbs/<id>-dark.png`, both drawn when a page is left. Dark mode shows the dark one, falling back to the light one until it exists. Backups carry only the light one | Exact colours (same `inkColor` mapping as the canvas) instead of a colour filter. Costs one more 480 px render on leaving an edited page |
| A page card's ⋮ menu is faint (35%) until hovered, never hidden | The critique asked to hide it until hover, but a finger cannot hover on the Spin 3 |
| Material comes from `package:material_ui` | Flutter 3.50 split Material into its own package. Do not import `package:flutter/material.dart`. |

## Conventions

- **Commits:** never add a `Co-Authored-By` trailer or any other Claude attribution to commit messages. Commit only when the user asks.
- **Packages:** ask before adding any pub package.
- **Checks before calling work done:** `dart format lib test`, `flutter analyze` (clean), `flutter test`, and `flutter build windows --release` for anything touching input or rendering.
- **Native files** in `windows/` use CRLF line endings; scripted edits must match that.

## Pending approval (do not add without asking the user)

| Package | Purpose |
|---|---|
| Riverpod | State management (fallback: plain `ChangeNotifier`) |
| window_manager | Title bar, window size memory |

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
- [x] Lag check, release build: better, still noticeably behind OneNote
- [x] Palm on screen while writing: yes, it draws, so palm rejection is needed
- [x] Decide: Flutter built-in input is enough
- [x] Research delegated ink trail: see docs/delegated-ink-trail.md
- [x] Barrel button: no longer needs the exact bit. Any stylus button bit other than tip contact (`kPrimaryButton`) counts as the barrel. Confirmed working on the Spin 3

### Step 0b: delegated ink trail spike (native, windows/runner)
- [x] `windows/runner/ink_trail.{h,cpp}`: D3D11 + DComp device, ink trail device, topmost target on the Flutter view HWND, visual with trail
- [x] Subclass view HWND: pen down starts trail, pen update adds coalesced points (`GetPointerPenInfoHistory`) with pressure radius, pen up stops; eraser end skipped
- [x] Time-based removal (40 ms, 8 ms timer)
- [x] Release build launches cleanly (Impeller OpenGLES backend)
- [x] Tested on the Spin 3: trail was laggy and visibly offset from the real ink. Worse than without it.
- [x] Decision: removed. Native code, CMake changes, channel and Dart service deleted; runner is back to the Flutter template.
- [x] Decide: fall back to prediction only (user: app feels optimised without the trail)

### Step 0c: usable tools (user prerequisite)
- [x] Tool model `lib/ui/canvas/tools/ink_tool.dart`: pen, pencil, eraser; colour; thickness remembered per tool; shared pressure-to-width model (`InkWidths`)
- [x] Freeform-style floating palette `lib/ui/palette/tool_palette.dart`: tool nibs, 6 colours, thickness preview and slider; scales down on short windows
- [x] Pen: pressure width 30-100% of thickness. Pencil: narrower, one shade per stroke from average pressure (per-point shading returns with shaders in step 4)
- [x] Eraser: whole-stroke eraser with outline cursor; pen's eraser end always erases
- [x] Touch never draws (simple palm rejection until step 1 adds touch pan/zoom)
- [x] Unit tests for the tool model and stroke outline (12 tests pass)
- [x] User feedback: thickness feels okay; app feels optimised

### Step 1: scaffold and camera
- [x] `flutter create --platforms=windows --empty`
- [x] Folder structure, strict `analysis_options.yaml`, docs, CLAUDE.md
- [x] `git init`
- [x] First commit (575112c, branch main)
- [x] Camera: pure-Dart `Camera` (offset + scale, 10%-800%) in `domain/geometry/camera.dart` instead of a `Matrix4`; screen-to-page conversion
- [x] Finger pan, pinch zoom, trackpad pan/pinch, mouse wheel zoom to cursor, middle-drag pan
- [x] Palm rejection pulled forward from step 2: `PenProximity` blocks touch and emulated mouse while the pen is down or within 500 ms
- [x] Zoom indicator bottom-left; tap resets to 100%
- [x] Unit tests for coordinate conversion and palm rejection; widget test for wheel zoom
- [x] Release build
- [x] User test 1: zoom choppy and pan jumpy on touch, trackpad and mouse. Cause: every camera frame redrew all committed vectors (Impeller has no raster cache). Fix: `InkRaster` image cache, transformed while moving, retaken crisp on settle; mouse wheel zoom eased over a few frames
- [x] User retest: smooth; thickness constant on screen and zoom feel approved; palm does not pan
- [x] Commit (`2a9cf03`)

### Step 2: pen engine
- [x] Stylus draws, inverted stylus erases, touch pans (route by `PointerDeviceKind`) (done in step 1)
- [x] Palm rejection: drop touch while pen hovers or is down, plus about 500 ms grace (done in step 1)
- [x] Stroke points in `Float32List` (x, y, pressure, time ms), 16 bytes per sample; outline cached as `Float32List` (lazily, on first paint) instead of a `Path`
- [x] Smooth filled stroke outlines: own perfect-freehand-style algorithm in `lib/domain/geometry/stroke_outline.dart` (streamline smoothing, pressure easing, round caps), drawn with quadratic midpoint curves. Fixes the pixelated look vs OneNote. No package needed.
- [x] Pressure curve setting: light / normal / firm (`PressureCurve`, exponent 0.6 / 1 / 1.7), tune menu in the top bar
- [x] Incremental outline: not needed. Measured (AOT): 25 us for 200 samples, 0.4 ms for 3,000 (about 20 s of writing). Revisit only if profiling shows it
- [x] Live stroke on its own repaint layer (`LiveInk`); committed strokes in one `InkRaster`
- [x] Viewport culling: raster retakes draw only strokes overlapping the raster area (linear bounds check). No spatial index: a bounds scan of 5,000 strokes costs microseconds; add one only if profiling shows it
- [x] Predictive points for the live stroke
- [x] Eraser: stroke eraser and partial eraser (palette toggle when the eraser is selected). Partial cuts strokes at the eraser rim (`domain/geometry/erase_circle.dart`), interpolating all channels; one drag is one undo step
- [x] Profile, 5,000 strokes, 20 s aggressive auto pan + zoom (60%-350%): p90 4.1 ms total, 18 of 1,115 frames over 16.7 ms (all raster retakes during zoom-out). Not a clean 60 fps under that stress; see Decisions
- [x] User test: feels okay
- [x] Pen barrel button with a setting (tune menu): erase (default), pan or lasso. A gesture keeps the tool it started with
- [x] Lasso tool (pulled forward from step 6): loop selects strokes with at least half their samples inside; drag inside the dashed frame to move; Delete/Backspace or the floating pill deletes; Esc deselects. Move and delete are undoable. Selected strokes leave the raster and draw on the live layer so dragging never retakes it
- [x] User test on the Spin 3: barrel button works
- [x] Commit step 2

### Step 3: document model and undo
- [x] `domain/models`: `PageContent` (renamed from Page: clashes with Flutter's `Page`), sealed `CanvasObject` (Stroke, TextBlock, StickyNote, ShapeObj, ImageObj); `Bounds`, `Box`, `Similarity` in `domain/geometry`. `InkStroke` replaced by the domain `Stroke`
- [x] Command stack (`domain/commands/command_stack.dart`), pulled into step 1 at the user's request
- [x] Stroke add, erase gesture and clear as undoable commands (in `ui/canvas/ink_buffer.dart` until the domain model exists)
- [x] Move commands onto the domain model: `EditPage` (add, remove, clear, replace for style change, transform) and `MoveObjects`. `InkBuffer` now edits a `PageContent` only through them
- [x] Binary/JSON serialisation with round-trip tests: `data/services/page_codec.dart`, format v1 (see Decisions)
- [x] User check on the Spin 3: feels good
- [x] Commit step 3
- [x] Undo/redo keyboard shortcuts (Ctrl+Z, Ctrl+Y, Ctrl+Shift+Z) and top-bar buttons

### Step 4: palette and brushes
- [x] Floating palette with a grip: drag it and it docks to the nearer side (tools flip to point at the canvas). Pen, marker, highlighter, pencil, crayon, eraser, lasso. Sits below the top bar and scales down on short windows
- [x] Width slider, colour swatches, own HSV colour picker (no package; user's choice), undo/redo moved into the palette. Colour and thickness remembered per tool; highlighter defaults to yellow
- [x] Brush looks: one grain shader `assets/shaders/brush_grain.frag` for pencil (fine graphite) and crayon (waxy skips), fixed to the page. Marker bleed is a blurred halo pass, highlighter is `BlendMode.multiply`; neither needs a shader
- [x] Speed thins pencil and highlighter; highlighter ignores pressure (chisel tip). Pressure still drives pen, marker, pencil and crayon width
- [x] Dev brush sheet (`WJ_BRUSH_SHEET`) renders every brush to a PNG for checking looks off-device
- [x] User check on the Spin 3 (after fixing a release-only accessibility crash on palette clicks; see Gotchas)
- [x] Commit step 4 (`2335399`)

### Step 4b: ruler (split out of step 4 at the user's request)
- [x] Draggable, rotatable ruler on the canvas; strokes near its edge snap straight (`domain/geometry/ruler.dart`, toggle in the top bar)
- [x] User check on the Spin 3: two-finger turn, writing along both edges
- [x] Commit

### Step 5: storage and library
- [x] Storage: plain files instead of Drift (user's choice). `data/repositories/library_repository.dart`; models in `domain/models/library.dart`
- [x] Repository, debounced autosave (1 s, plus on leaving the page and on app exit), lazy page loading
- [x] Sidebar: notebook switcher (new, rename, delete), sections (new, rename, delete). Page list is the grid; there is no sidebar inside the canvas yet, go back to switch pages
- [x] Library grid: page cards with title and modified date (thumbnails are step 7); new, open, rename, delete with confirm
- [x] Export the open page as PDF (user request)
- [x] Library is the home screen; pen spike deleted (other `lib/ui/dev/` tools kept for profiling)
- [x] User check on the Spin 3: data survives closing the window (save on close works), PDF opens and looks right
- [x] Commit

### Step 6: canvas objects
- [x] Sticky notes (pastel colours, shadow, editable text); colour dots on the selection pill
- [x] Text blocks (`TextField` overlay while editing, painted text otherwise)
- [x] Shapes and lines: rectangle, ellipse, line, arrow, in the current ink colour (no fill or restyle UI yet)
- [x] Images: paste (Ctrl+V), drag and drop, file picker
- [x] Select, move, resize, rotate for objects and strokes alike
- [x] PDF export draws every object type and uses a Save As dialog
- [x] Release build and user check on the Spin 3 (after fixing Backspace in text fields and removing the button ripple)
- [x] Commit

### Step 7: backup
- [x] Export all notebooks to one file (sidebar: Back up library); import adds them back (Restore from backup)
- [x] Page thumbnails in the library grid (rendered on leaving a page, not in an isolate: see Decisions)
- [x] User check on the Spin 3: back up, restore into the same library, thumbnails after editing
- [x] Commit

### Step 8: later
- [x] Search (titles and typed text; sidebar box, Ctrl+F, Esc clears, results across all notebooks)
- [x] User check and commit for search
- [x] Handwriting-to-text (Windows InkAnalyzer, native; select ink, To text)
- [x] Accuracy: every stroke marked Writing (`SetStrokeDataKind`), point timestamps sent (fixed 150 ms gap between strokes), points smoothed like the drawn ink (`Handwriting.screenPoints`). If it degrades, the next option is cloud OCR (needs approval: online, paid, notes leave the device)
- [x] User check on the Spin 3: real handwriting reads well
- [x] Commit handwriting
- [x] Shape snapping: hold the pen still 0.5 s before lifting; a line, ellipse or rectangle becomes clean ink in the same brush (`snapShape` in `domain/geometry/shape_snap.dart`, `InkBuffer.snapLive`). Axis-aligned only; no triangles or arrows
- [x] Dark mode: follows the Windows setting (in-app override added later in Settings). Chrome colours from the `AppChrome` theme extension; dark paper; near-black ink shows near-white (`inkColor`, stored colours unchanged); highlighter uses screen blend on dark paper. PDF stays light
- [x] User check on the Spin 3 (snapping, dark mode, Ctrl+Z after zoom) and commit
- [ ] Sync: placeholder only. Settings shows a disabled "Sync, Coming soon" row (user's choice). Recommended when built: a library-folder setting so the library can live in OneDrive (no package; one device at a time; reload when files change underneath). A cloud backend needs object ids, accounts and conflict merging

## Known gaps

Built on purpose without these; pick them up when the user asks.

- Shapes have no fill, and text and shapes cannot be recoloured after inserting (they take the current ink colour). Only sticky notes recolour, from the selection pill.
- Object rotation does not snap to angles (the ruler does).
- Ink written on a sticky note does not move with the note.
- Touch only pans and zooms; it cannot select objects or move the selection.
- Pictures no page uses any more stay in `images/` (no clean-up).
- No page list inside the canvas; go back to the library to switch pages.
- PDF export is one page at a time; no section or notebook export.
- Restoring a backup always adds copies; there is no "replace my library" option.
- A page left by closing the app keeps its old thumbnail until next opened and left with the back button.
- Library search highlights nothing in the results.
- The handwriting language is whatever Windows uses by default; there is no picker.

## Spike results

Run 1 showed only the last event, and Windows' mouse emulation after the pen lifts overwrote the readings. Run 2 used the session summary.

| Reading | Value |
|---|---|
| Device kind while writing | `stylus` |
| Pressure | 0 .. 1024, 1024 levels (Windows Ink normalised) |
| Eraser end | Works, reported as `invertedStylus` |
| Pen hover | Reported as `stylus` and `invertedStylus` (plus `mouse` emulation after lift) |
| Hover distance | Not reported (always 0) |
| Buttons | 0x7 seen across all devices; any stylus bit other than tip contact is treated as the barrel button (works) |
| Tilt and orientation | Not reported (always 0); AES 1.0 limit |
| Events/s while down | About 150 peak |
| Palm touches | Draw strokes, so palm rejection is needed |
| Visible lag | Debug: obvious. Release with prediction: better. Delegated ink trail made it worse (laggy, offset); removed. User now finds it optimised. |
| Decision | Flutter's built-in input. No `stylet`, no FFI. |

## Gotchas

- Never judge ink latency in a debug build. Use `flutter run --release -d windows` or the release exe.
- OneNote draws ink through Windows Ink's low-latency path, outside the app's frame loop. Flutter trails by a frame or two; we cover that with prediction. The delegated ink trail was tried and rejected (see Decisions), so don't retry it without a way to sync to Flutter's presented frames.
- Pen positions arrive pixel-snapped. Always draw strokes through `strokeOutline` (smoothing + filled outline), never as raw line segments, or they look pixelated.
- `PointerDeviceKind` is not exported by `material_ui`; import it from `dart:ui`.
- Flutter's Windows stylus support (flutter#165323) is recent, but works on Flutter 3.50.1 with this pen, eraser end included.
- After the pen lifts, Windows sends `mouse` events. Do not treat those as a real mouse for tool switching; ignore mouse events for a short window after stylus activity.
- `PointerHoverEvent` is not exported by `material_ui`; import it from `package:flutter/gestures.dart`.
- Every child of the canvas view's root `Stack` must be `Positioned`. A non-positioned child (even a zero-size placeholder) sizes the Stack and collapsed the canvas to 0x0 once.
- The plan file lives outside the repo at `C:\Users\ralph\.claude\plans\hello-let-us-plan-serene-shamir.md`. This handoff is the in-repo source of truth.
- Run `dart format lib test` before analysing; the lints require trailing commas.
- Canvas keyboard shortcuts (`CallbackShortcuts` in `CanvasView`) sit nearer a focused `TextField` than Flutter's text-editing shortcuts, so they would swallow Backspace, Ctrl+Z and Ctrl+V. They are switched off while an object is being edited; keep it that way for any new text field on the canvas.
- Anything floating near the selection (the pill) must stay clear of the frame handles, or it swallows the press on them (`_selectionActions` places it above the rotate knob).
- Scripted edits from bash: heredocs can eat backslashes, so `'\n'` in Dart source has arrived as a real newline twice. Check files after scripted edits that contain escapes, or use the editor tool.
- `flutter build windows` can fail with `C1083: Cannot open source file ... cpp_client_wrapper\core_implementations.cc` after `windows/flutter/ephemeral` is regenerated (e.g. by `flutter test` or a pub get). The first build copies the wrapper sources too late; run the build again and it succeeds. Our CMake is the stock template, so this is a Flutter tooling race, not our config. `LNK1104` on `waltzjotter.exe` means an instance is still running; build `--profile` instead (separate output folder) if you need to keep it open.
- Checking handwriting recognition without the pen: `flutter build windows --profile --dart-define=WJ_HANDWRITING_CHECK=true`, run the exe (it exits by itself), then read `%TEMP%\waltzjotter_handwriting.txt` (`ok: "..."` or the error).
- Checking brush looks without the device: `flutter build windows --profile --dart-define=WJ_BRUSH_SHEET=true`, run the exe (it exits by itself), then open `%TEMP%\waltzjotter_brushes.png`.
- Release builds crashing with `0xc0000005` in `flutter_windows.dll` (Event Viewer, Application log, ID 1000): symbolise the fault offset with `flutter_windows.dll.pdb` from `<flutter>/bin/cache/artifacts/engine/windows-x64-release/` via dbghelp. One cause so far: two OverlayPortal owners (Tooltip, Slider value indicator) merging into one semantics node, which orphans an overlay node in traversal order and crashes the engine's accessibility bridge (`CreateRemoveReparentedNodesUpdate`) on a later click. Only shows when Windows accessibility is active, so not in every run. A tooltip on a widget with no tap action, or a Slider, needs `Semantics(container: true)`; `test/ui/semantics_tree_test.dart` checks for orphans. A debug-run log line `Failed to update ui::AXTree ... will not be in the tree` is the early warning.
- Canvas shortcuts (Ctrl+Z, Ctrl+Y, Delete) only fire while keyboard focus is inside the canvas's `Focus`. On the Spin 3 they died after zooming; tests could not reproduce what took focus, so `_takeFocus` (canvas view) reclaims it on every press, scroll and trackpad pinch on the page, except while a canvas text box is edited.
- A "disconnect" during handwriting tests on 2026-12-14 was explorer.exe restarting (Application log, Winlogon ID 1002 "The shell stopped unexpectedly"), not the app: no waltzjotter crash was logged and the debug self-check did not repeat it. No dump, cause unknown; went away by itself. If it returns, test To text on mouse-drawn ink to split InkAnalyzer from Windows pen features, and ask before enabling `LocalDumps` for explorer.exe.
- Profiling without hands on the device: `flutter build windows --profile --dart-define=WJ_SYNTHETIC_STROKES=500 --dart-define=WJ_AUTO_CAMERA=true`, then open any page: it loads 500 strokes and pans/zooms for 20 s, then stops. Synthetic pages never autosave, so the real page is untouched. Read memory with `Get-Process waltzjotter` (PrivateMemorySize64). Task Manager's figure includes GPU driver pools.

## Session log

- **2026-12-11:** Planned the app (React was considered, then switched to Flutter for Windows). Scaffolded the project, set up the folder structure, lints and docs, and built the pen spike. Ran the pen spike twice on the Spin 3: pressure, eraser end and hover work; no tilt; palms draw. Decided on Flutter's built-in input. Next: confirm lag, first commit, then step 1 camera.
- **2026-12-11 (later):** Release build still lags OneNote. Researched the Windows 11 delegated ink trail (DirectComposition): workable via our own topmost DComp target on the Flutter view HWND. Next: native spike 0b.
- **2026-12-11 (later):** Built the native delegated ink trail (0b) and usable tools (0c): pen, pencil, eraser, colours, per-tool thickness, Freeform-style palette. Next: test the trail on the Spin 3 against OneNote.
- **2026-12-11 (later):** Ink trail tested on the Spin 3: laggy with a weird offset. Removed it completely. Kept tools and prediction; user is happy with thickness and speed. Next: step 1 camera.
- **2026-12-11 (later):** Strokes looked pixelated vs OneNote. Replaced per-segment lines with smoothed, filled outlines (own implementation, tested). Pencil now uses one shade per stroke until brush shaders.
- **2026-12-11 (later):** Committed tools (`a60f422`) and smooth outlines (`25176ba`). Tidied this handoff and added the no co-author commit rule. Next: user verdict on stroke smoothness, then step 1 camera.
- **2026-12-11 (later):** Step 1 camera. New home `lib/ui/canvas/canvas_view.dart` (drawing code moved out of the spike), strokes in page coordinates, `Camera` value class, touch/trackpad/wheel/middle-drag navigation, palm rejection, zoom indicator. Thickness is screen-constant (zoom in to write finer). 24 tests pass. Release build succeeds on the second run (Flutter wrapper-copy race, logged in Gotchas). Next: Spin 3 test, commit, then step 2.
- **2026-12-11 (later):** User found zoom choppy and pan jumpy on every input. Root cause: full vector redraw per camera frame. Added `InkRaster` (committed ink as one image with a 50% margin; transformed while moving, retaken crisp 150 ms after the camera settles; new strokes painted onto it incrementally), cached sealed stroke paths, and eased wheel zoom. Added undo/redo (`CommandStack`; strokes, erase gestures, clear). Eraser hit test now checks segments, not just samples. 33 tests pass, release build OK. Next: Spin 3 retest, commit, step 2.
- **2026-12-11 (later):** User saw 309 MB in Task Manager. Added profiling flags (`WJ_SYNTHETIC_STROKES`, `WJ_AUTO_CAMERA`) and measured: no leak, but driver-pooled raster buffers held about 180 MB after motion. Cut the margin to 25% and made motion retakes half resolution; memory after motion dropped from 388 to 277 MB private. Next: Spin 3 retest (smoothness and memory), commit, step 2.
- **2026-12-11 (later):** User approved step 1 feel; committed `2a9cf03`. Step 2: frame-time logging for profiling runs (`%TEMP%\waltzjotter_frames.txt`), auto camera on a vsync ticker (Windows timers tick at about 15.6 ms, which halved the frame rate). Packed `Float32List` stroke storage with lazy outline cache, raster retakes culled to the view and batched once per frame, vector page picture removed, pressure curve presets, partial eraser with exact rim cuts and single-step undo. 5,000 strokes: 18 of 1,115 frames over budget (was 24), memory after motion about 330 MB (was 390). Tiles and incremental outline deferred on measurements. 47 tests pass. Next: Spin 3 test, commit, step 3.
- **2026-12-11 (later):** User: step 2 feels okay. Added the pen barrel button (setting: erase / pan / lasso; detected as any non-contact stylus bit) and a lasso tool (select, move, delete, all undoable). A widget test caught a real bug: a non-positioned `SizedBox.shrink` in the root Stack collapsed the whole canvas to 0x0; Stack children there must stay `Positioned`. 60 tests pass, release build OK. Next: Spin 3 test of barrel and lasso, commit, step 3.
- **2026-12-11 (later):** Step 3. Pure-Dart document model (`PageContent`, sealed `CanvasObject` with Stroke and boxed text, sticky, shape and image objects), domain commands (`EditPage` with insert/remove/replace ops, `MoveObjects`), and `PageCodec` (binary strokes, JSON for other objects, versioned, aligned, truncation-safe). `InkBuffer` rewired onto the model; `InkStroke` removed, painting moved to `ui/canvas/painting/stroke_painting.dart`. 95 tests pass, profile build OK. User check passed; committed. Next: step 4.
- **2026-12-11 (later):** Step 4. User chose: own colour picker, ruler split into step 4b, palette that docks left or right. Added marker, highlighter and crayon (brush codes 3-5), per-tool colour, speed thinning for pencil and highlighter, one grain shader for pencil and crayon (page-fixed via `PageMap`), marker bleed halo, highlighter multiply. Palette gained a grip, docking, undo/redo and a custom colour button; it now sits below the top bar after a widget test caught them overlapping. Brush looks tuned from the `WJ_BRUSH_SHEET` render (first pass was too blotchy). 104 tests pass, release build OK. Next: Spin 3 check, commit, step 4b ruler.
- **2026-12-12:** User: the step 4 release build quit on clicks. Native crash in the engine's Windows accessibility bridge: the new palette grip's tooltip and the thickness slider merged into one semantics node and orphaned the slider's overlay node. Fixed with `Semantics(container: true)` on both, added an orphan check test, confirmed by replaying the crashing clicks on the release exe. 106 tests pass. User check passed; committed. Next: step 4b ruler.
- **2026-12-14:** Steps 4b and 5. Ruler: screen-fixed, moved by touch or mouse, turned with two fingers, 15 degree snap; strokes started near an edge draw straight beside it. Storage: user chose plain files over Drift (no package): JSON index plus one `PageCodec` blob per page, atomic writes, corrupt files kept aside. Library home screen (notebook switcher, sections, page grid), page screen with autosave, rename and PDF export (hand-written PDF, page rendered as one image). Pen spike deleted. Canvas widget tests now pump `CanvasView` directly. 123 tests pass, release build OK. Next: Spin 3 check, commit, step 6.
- **2026-12-14 (later):** User: brush size changed with zoom. Strokes now take thickness in page units; eraser stays screen-sized; grain no longer scales with drawing zoom; ruler gap follows zoom. 124 tests pass.
- **2026-12-14 (later):** User checked on the Spin 3: ruler, save on close, autosave and PDF all good. Committed steps 4b and 5. Next: step 6.
- **2026-12-14 (later):** Step 6. User approved `file_selector`, `pasteboard` and `desktop_drop`. Insert menu for sticky notes, text, shapes and pictures; objects painted in the raster with ink; select tool now picks, drags, resizes and rotates any object; text edited in a camera-following overlay; pictures stored under `images/` and cached decoded; PDF export covers objects and gets a Save As dialog. Fixed the selection pill covering the rotate handle (caught by a widget test). 140 tests pass, profile build OK. Next: release build, Spin 3 check, commit.
- **2026-12-14 (later):** User: Backspace did nothing in text fields (canvas shortcuts sat nearer the field than Flutter's text keys; now off while editing) and asked for no ripple on clicks (`NoSplash`). User check passed; committed step 6. Next: step 7.
- **2026-12-14 (later):** Step 7. Backup to and restore from one `.wjbackup` file (own gzipped container, import merges with fresh ids, validated before writing). Page thumbnails rendered when leaving a page (not in an isolate: Flutter cannot draw there) and shown in the grid. `pagePdf` and thumbnails share `renderPage`. 143 tests pass, release build OK. Next: Spin 3 check, commit, step 8.
- **2026-12-14 (later):** User check of step 7 passed; committed.
- **2026-12-14 (later):** Step 8, search: page text stored in the index on save, backfilled once for older pages; sidebar search box (Ctrl+F) with results across notebooks and snippets. 150 tests pass, release build OK. Next: user check, commit.
- **2026-12-14 (later):** Search committed.
- **2026-12-14 (later):** Handwriting to text. User chose Windows InkAnalyzer and convert-on-request. Native C++/WinRT channel in the runner (worker thread, reply via window message, runner raised to C++20); spike confirmed it runs in the desktop app (synthetic loop read as "o"). Selection pill gains To text: ink becomes a text block in place, one undo step. 153 tests pass (recogniser mocked), release build OK. Next: Spin 3 check with real writing, commit.
- **2026-12-14 (later):** User: handwriting recognition is not accurate enough. Proposed fixes recorded in the step 8 checklist (writing stroke kind, timestamps, then smoothed points). Rewrote this handoff to current state: git status, what runs, stale decisions (page format now persisted, grain in page units, PDF Save As, search index), Known gaps section, new gotchas.
- **2026-12-14 (later):** Handwriting accuracy fixes 1 and 2: `SetStrokeDataKind(Writing)` on every stroke, and point timestamps plus stroke start and duration from the time channel (fixed 150 ms between strokes). Self-check now reads "10" for the synthetic "lo" (was "o"). 153 tests pass, release build OK. Next: Spin 3 retest, commit.
- **2026-12-14 (later):** User reported a crash during To text and Ctrl+Z trouble. The crash was the Windows shell restarting, not the app (see Gotchas); user says it is fine now. Ctrl+Z code reviewed, no fault found; symptom never described, so nothing changed. Suspect if it returns: canvas loses keyboard focus and a canvas press does not take it back.
- **2026-12-14 (later):** Handwriting accuracy fix 3: points sent to InkAnalyzer are smoothed like the drawn ink (`Handwriting.screenPoints`, tested). Self-check still "10" (its synthetic strokes are already smooth, so it cannot show the gain). The only saved page is empty, so no real ink to measure offline. 155 tests pass. Next: user writes several lines on the Spin 3 and tries To text.
- **2026-12-14 (later):** User verified handwriting accuracy on the Spin 3 with fix 3 in the release build. Accuracy notes in step 8 shortened. Committed. Next: user pushes; shape snapping.
- **2026-12-14 (later):** Step 8 shape snapping and dark mode (user chose hold to snap, clean ink result, chrome plus dark paper). Line test uses distance from the chord and no doubling back, not path length (pen jitter inflates it). 164 tests pass, release build OK. Next: Spin 3 check, commit.
- **2026-12-14 (later):** Ctrl+Z / Ctrl+Y stopped working after zooming on the Spin 3. Probes (wheel, badge, pinch, trackpad, slider, buttons) all kept focus in tests, so the trigger is device-side; fix: any press, scroll or pinch on the page reclaims focus (`_takeFocus`), test added. 165 tests pass, release build OK.
- **2026-12-14 (later):** User verified the shortcut fix on the Spin 3. Committed shape snapping, dark mode and the focus fix. Step 8 done.
- **2026-12-14 (later):** Discussed sync options (OneDrive library folder recommended; cloud backend is weeks of work). User chose a "Coming soon" placeholder for now: disabled Sync row in the library sidebar. 166 tests pass.
- **2026-12-14 (later):** User pasted a design critique; asked for settings first. Added the Settings dialog (theme System/Light/Dark saved to `settings.json`; backup, restore and the sync placeholder moved in from the sidebar). 167 tests pass, release build OK. Remaining critique items at that point: thumbnails in dark, card hover menu, muted dates, search fill and Ctrl+F badge, active section pill, softer New page button, empty-state hints, title bar seam.
- **2026-12-15:** Library polish from the critique: dark previews (`-dark.png`, drawn on leaving a page; backups skip them), cards with a border, hover lift and faint ⋮ menu, muted dates, filled search box with a Ctrl+F key badge, pill behind the open section, tighter Sections header. Checked by rendering the library light and dark to PNG in a throwaway test (fixed: empty cards showed white paper in dark). 168 tests pass. Not done from the critique: softer New page button, empty-state hints, title bar seam (needs `window_manager`, pending approval), page templates (a feature, not polish).
