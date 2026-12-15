# Handoff

Read this first in every new session, then [CLAUDE.md](CLAUDE.md) (commands, architecture, conventions) and [docs/architecture.md](docs/architecture.md). Update the status, checklist and session log before ending a session. Full history is in git; this file keeps only what the code and CLAUDE.md don't say.

## Where we are

- **Current step:** plan steps 0-8 done; sync is out of scope for v1. Now: performance work driven by profiling, then the user's pick from Known gaps.
- **Last session:** 2026-12-15.
- **State:** `flutter analyze` clean, 170 tests pass, release build OK.
- **Not yet checked on the Spin 3:** "Predict pen tip" toggle and the stroke path cache.
- **Git:** `main`, remote `origin` = https://github.com/ramitannn/Waltzjotter.git. Latest commit not pushed. The user pushes.
- **What runs:** library home (notebooks, sections, page grid with light and dark thumbnails, search with Ctrl+F, Settings dialog for theme, backup, restore and a disabled sync row). A page opens in `PageScreen`: infinite canvas, autosave, rename, PDF export. Canvas: pen, marker, highlighter, pencil, crayon, stroke and partial eraser, select tool (move, resize, rotate any object), sticky notes, text, shapes, pictures (insert, paste, drop), ruler, shape snapping, handwriting to text, undo/redo, dark paper.

## Project in one paragraph

Waltzjotter is a Windows desktop app built in Flutter. It looks and feels like Apple Freeform (infinite canvas, floating pen palette, realistic pens, sticky notes) and is organised like OneNote (notebooks > sections > pages, each page one canvas). Pen-first on the Acer Spin 3 (Wacom AES 1.0 pen, Windows Ink). Local-first, single user, no accounts or sync in v1. Must feel fast on a modest laptop.

## Decisions made

| Decision | Why |
|---|---|
| Flutter, Windows desktop only; web dropped | User's choice. Native gives better pen input than the browser. |
| Flutter's built-in pen input; no `stylet` or FFI | Spike: pressure (1024 levels, Windows Ink normalises the pen's 4096), eraser end, hover and barrel button all arrive as `PointerEvent`s. No tilt, orientation or hover distance (AES 1.0 limit). |
| No delegated ink trail | Built and tested on the Spin 3: laggy and offset from the real ink. Latency work stays in Dart (raster cache, live-only repaint, prediction). Research in docs/delegated-ink-trail.md. |
| Own canvas engine (`Listener`, `Camera`, `CustomPainter`), not `InteractiveViewer` | `InteractiveViewer` caps zoom and its gestures fight pen input. |
| Palm rejection: touch and emulated mouse ignored while the pen is down or seen within 500 ms; touch only pans and zooms | Spike: palms drew strokes. |
| Brush thickness and grain in page units; eraser in screen pixels | User's choice (2026-12-14): width changing with zoom was confusing. |
| Committed ink drawn from one cached raster (`InkRaster`), 25% margin, half resolution while moving, crisp on settle | Impeller has no raster cache, so vector redraws stuttered. The 50% margin and full-res retakes reached 440 MB because the GPU driver pools freed buffers; now about 265-277 MB. |
| Finished strokes cache their `Path` (`Expando` in `stroke_painting.dart`, keyed with the stroke's corner so `translate` rebuilds it) | Profiled 2026-12-15: rebuilding paths cost about 25 ms per retake at 1,300 visible strokes; outlines were cheap. |
| Tiles deferred; keep the single raster | 5,000 strokes under 20 s of 60%-350% zoom swings: p99 21.8 ms, 19 of 1,267 frames over 16.7 ms. Map-style tiles are a large change for that. Revisit if real pages hitch. |
| No spatial index | A bounds scan of 5,000 strokes per retake costs about 0.5 ms. |
| Storage is plain files, no database (user's choice) | No package, no codegen. Atomic writes, corrupt files set aside. Sync IO on the UI thread is fine at current sizes. |
| Page blob: raw f32 samples (time kept), other objects as JSON | Exact and one-copy decode. About 1.2 MB per dense 500-stroke page; delta-encode and quantise in a later version if pages grow. |
| No object ids yet | Undo and selection use identity. Add ids when sync or links need stable references. |
| Highlighter multiply applies only once committed | The live layer is transparent, so an in-progress highlighter shows a plain tint. Fix only if the user minds. |
| PDF export hand-written: one image per page (3 px per unit, max 6000 px), cropped to content | No package and keeps every brush look. Not vector, no text layer. |
| Ruler is screen-fixed; 15 degree snap within 2 degrees; pen within 24 px of an edge draws along it | Freeform and Apple Notes behaviour. |
| Pictures stored once under `images/`, decoded into `CanvasImages`; pasted BMP re-encoded to PNG | Pages stay small. No clean-up of unused pictures yet. |
| Text edited in a camera-following `TextField` overlay; new text and notes are drafts until editing ends | Cancelling leaves no undo step; empty text is dropped. |
| Resize: a single boxed object resizes its box; mixed selections scale uniformly | `Similarity` stays uniform so strokes keep their look. |
| Backup restore always adds copies with fresh ids, validated before writing | A wrong file costs a duplicate, never data. |
| Thumbnails render on the main isolate when leaving a page | Flutter cannot draw in a background isolate. A page left by closing the app keeps its old preview. |
| Search reads only `library.json` | Instant, never opens page files. Handwriting is not searchable. |
| Handwriting recognition: Windows `InkAnalyzer`, native C++/WinRT, convert on request (user's choice) | Offline and free. Accuracy needed: every stroke marked Writing, real timestamps, points smoothed like the drawn ink. Next option if it degrades: cloud OCR (needs approval). |
| Shape snapping: hold still 0.5 s; result is clean ink, not a shape object (user's choice) | Keeps brush look and partial eraser. Risk: a large letter held still can snap. |
| Dark mode: chrome plus dark paper; stored colours unchanged, near-black ink shown near-white | PDF stays light. Sticky notes keep their pastel paper. |
| Theme lives in `settings.json`, not `library.json` | Backups never carry preferences. |
| Second critique rejected in part: no page boundary or default grid (infinite canvas by design), no bundled Inter font (Segoe UI is native and needs no asset), shapes and text stay in the Insert menu (as in Freeform), palette already groups tools, colours and size with a slide-out active nib | Critique was written from an older screenshot; tooltips, active state, colour picker and thumbnails already existed |
| Title bar: native bar tinted through DWM (`DWMWA_CAPTION_COLOR`), not a custom Flutter title bar (user's choice) | No package; keeps native buttons, drag and Snap Layouts. Re-applied after `WM_DWMCOLORIZATIONCOLORCHANGED`, because the template resets the bar to the Windows theme. Windows 10 ignores the colour |
| Page card's menu is faint until hovered, never hidden | A finger cannot hover on the Spin 3. |
| Tune settings (pressure curve, barrel button, prediction) reset on each start | Not persisted yet; nobody has asked. |

## Pending approval (do not add without asking)

| Package | Purpose |
|---|---|
| Riverpod | State management (fallback: plain `ChangeNotifier`) |
| window_manager | Window size memory (title bar no longer needs it) |

## Open work

- [ ] Spin 3 check of the prediction toggle and the path cache (pan a heavy page by hand).
- [ ] If lag remains: the 19 slow frames are neither build nor raster time; likely `toImageSync` GPU work. One 135 ms frame is probably first paint on page open (every visible stroke builds its outline and path).
- [ ] Memory cost of cached paths on the Spin 3 not measured. If tight, keep paths only near the view.
- [ ] Sync: placeholder only. Recommended when built: a library-folder setting so the library can live in OneDrive (no package, one device at a time). A cloud backend needs ids, accounts and conflict merging.

### Design critiques

Library (first critique):
- [x] Settings dialog, dark previews, card hover menu, muted dates, search fill and Ctrl+F badge, section pill
- [x] Softer New page button (tonal)
- [x] Empty-state hints: empty section, no sections, no search hits (says handwriting is not searched)
- [x] Title bar seam: the native bar is tinted to `chrome.surface` and follows the in-app theme (`WindowCaption` -> `waltzjotter/window` channel -> DWM caption colour in `flutter_window.cpp`; no package). Windows 11 only
- [x] User check: title bar and library polish (2026-12-15, "working great")

Canvas (second critique):
- [x] Clear demoted to an icon after a separator, with a confirm dialog (Ctrl+Z still restores)
- [x] Zoom badge opens a menu: zoom in, zoom out, 100%, show everything (never past 100%)
- [x] Tooltips on icon buttons (already there)
- [x] Active tool state (already there: selected nib slides out)
- [x] Custom colour picker, page thumbnails, undo shortcuts, theme tokens (already there)
- [x] "Saved" indicator in the page header (muted "Saved" after the first autosave, red "Not saved" if a save fails; hidden until the first edit)
- [x] Single-key tool shortcuts: P pen, M marker, H highlighter, N pencil, C crayon, E eraser, V lasso (`InkTool.shortcut`; shown in palette tooltips; off while a text box is edited)
- [x] Dot grid toggle in the top bar (every 32 page units, doubled when zoomed out; view setting, not saved, not in PDF or thumbnails)
- [x] User check in the app: Clear, zoom menu, Saved label, letter keys, grid (2026-12-15, "good")
- [x] Commit
- Won't do: page boundary (infinite canvas by design), bundled Inter font (Segoe UI is native), shapes and text in the palette (stay in Insert, as in Freeform), the critique's colour values (theme tokens exist)

## Known gaps

Built on purpose without these; pick them up when the user asks.

- Shapes have no fill; text and shapes cannot be recoloured after inserting. Only sticky notes recolour.
- Object rotation does not snap to angles.
- Ink written on a sticky note does not move with the note.
- Touch cannot select or move objects.
- No page list inside the canvas; PDF export is one page at a time.
- Restore has no "replace my library" option.
- Search highlights nothing; no handwriting language picker.
- [README.md](README.md) still describes the step 0 pen spike.

## Gotchas

Not covered in CLAUDE.md:

- Never judge ink latency in a debug build. Use the release or profile exe.
- OneNote draws ink outside the app's frame loop, so Flutter trails by a frame or two; prediction covers it. Don't retry the delegated ink trail without a way to sync to Flutter's presented frames.
- Profiling memory: `Get-Process waltzjotter` (PrivateMemorySize64). Task Manager's figure includes GPU driver pools. Empty page floor is about 146 MB working set.
- The auto camera writes its stats only after the full 20 s on an open page; closing early leaves the old file.
- `LNK1104` while an instance is running: build `--profile` instead (separate output folder).
- Scripted edits from bash: heredocs can eat backslashes, so `'\n'` in Dart has arrived as a real newline. Check files after scripted edits with escapes, or use the editor tool.
- Release crashes with `0xc0000005` in `flutter_windows.dll` (Event Viewer, Application log, ID 1000): symbolise the offset with `flutter_windows.dll.pdb` from `<flutter>/bin/cache/artifacts/engine/windows-x64-release/` via dbghelp. Early warning in debug: `Failed to update ui::AXTree ... will not be in the tree`. Only shows with Windows accessibility active.
- Canvas shortcuts died after zooming on the Spin 3 (not reproducible in tests), so `_takeFocus` reclaims focus on every press, scroll and pinch on the page, except while a canvas text box is edited.
- A "disconnect" during handwriting tests (2026-12-14) was explorer.exe restarting (Winlogon ID 1002), not the app. If it returns, test To text on mouse-drawn ink, and ask before enabling `LocalDumps` for explorer.exe.

## Session log

- **2026-12-11:** Pen spike, delegated ink trail (rejected), tools and palette, smooth outlines, step 1 camera with raster cache, step 2 pen engine (packed strokes, partial eraser, barrel button, lasso), step 3 document model and page codec, step 4 brushes and palette.
- **2026-12-12:** Fixed the release-only accessibility crash (merged OverlayPortal semantics). Committed step 4.
- **2026-12-14:** Steps 4b-8: ruler, plain-file library with autosave and PDF, canvas objects, backup and thumbnails, search, handwriting to text, shape snapping, dark mode, focus fix, sync placeholder, Settings dialog.
- **2026-12-15:** Library polish and dark previews (committed `de723b7`). Predict pen tip toggle. Profiled lag on 5,000 synthetic strokes and added the stroke path cache: frames over budget 27 -> 19, build p99 8.4 -> 2.9 ms, total p99 33.8 -> 21.8 ms. Compacted this handoff (304 -> about 110 lines; details now in git history). Committed. Then: tonal New page button, empty-state hints, confirmed Clear, zoom menu. 172 tests pass, release build OK. Then the title bar tint (committed `f135cce`). Then the rest of the canvas critique: Saved label, letter-key tools, dot grid. 175 tests pass, release build OK, user checked. Committed.
