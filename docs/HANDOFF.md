# Handoff

Read this first in every new session, then [CLAUDE.md](../CLAUDE.md) (commands, architecture, conventions) and [architecture.md](architecture.md). Update the status, checklist and session log before ending a session. Full history is in git; this file keeps only what the code and CLAUDE.md don't say.

## Where we are

- **Current step:** plan steps 0-8 done; sync is out of scope for v1. Now: the user's checks of the 2026-12-19 work (Open work), and the lag the user reported on large pages (cause not found yet; see Open work).
- **Last session:** 2026-12-19.
- **State:** `flutter analyze` clean, 184 tests pass, release build OK (the new app icon is in it).
- **Not yet checked on the Spin 3:** "Predict pen tip" toggle, the stroke path cache, the third critique and the grid styles (see Open work).
- **Git:** `main`, remote `origin` = https://github.com/ramitannn/waltzjotter.git (lower case; the old mixed-case URL redirected). All pushed as of `9ba9099`; this handoff update is not committed yet. Commit and push only when the user asks; never add a co-author line.
- **What runs:** custom Windows title bar with the handwritten app icon. Library home in the Marksource-style look (notebooks, sections, page grid with light and dark thumbnails, search with Ctrl+F, Settings as grouped cards for theme, grid style, palette side, backup, restore, library folder and a disabled sync row). A page opens in `PageScreen`: infinite canvas, autosave with a Saved label, rename, PDF export. Canvas: pen, marker, highlighter, pencil, crayon, stroke and partial eraser, select tool (move, resize, rotate any object), sticky notes, text, shapes, pictures (insert, paste, drop), ruler, grid (dots, squares or lines), A4 sheet guide (portrait, landscape or off) that the PDF follows, ink on a sticky note moving with it, shape snapping, handwriting to text, undo/redo, letter-key tools with a "?" shortcuts sheet, S/M/L size presets, dark paper.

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
| PDF export hand-written: A4 sheets at print size (1 unit = 1/96 inch) on a fixed grid from the page origin, shown on the canvas as a sheet guide (grid menu: portrait, landscape or off; default portrait), empty sheets skipped, 2 px per unit (about 192 dpi), one sheet rendered at a time (2026-12-19) | One giant image made big boards tiny and heavy. A fixed grid, not one centred on the content, so the guide never moves and the user sees where pages break. Reverses the earlier "no page boundary" critique call at the user's request; it is a guide only, ink is not clipped. No package, keeps every brush look. Not vector, no text layer; a drawing across a sheet edge is cut. Next if files are still heavy: JPEG (needs the `image` package) or vector pen ink. |
| Ruler is screen-fixed; 15 degree snap within 2 degrees; pen within 24 px of an edge draws along it | Freeform and Apple Notes behaviour. |
| Pictures stored once under `images/`, decoded into `CanvasImages`; pasted BMP re-encoded to PNG | Pages stay small. No clean-up of unused pictures yet. |
| Text edited in a camera-following `TextField` overlay; new text and notes are drafts until editing ends | Cancelling leaves no undo step; empty text is dropped. |
| Resize: a single boxed object resizes its box; mixed selections scale uniformly | `Similarity` stays uniform so strokes keep their look. |
| Backup restore always adds copies with fresh ids, validated before writing | A wrong file costs a duplicate, never data. |
| Thumbnails render on the main isolate when leaving a page | Flutter cannot draw in a background isolate. A page left by closing the app keeps its old preview. |
| Search reads only `library.json` | Instant, never opens page files. Handwriting is not searchable. |
| Handwriting recognition: Windows `InkAnalyzer`, native C++/WinRT, convert on request (user's choice) | Offline and free. Accuracy needed: every stroke marked Writing, real timestamps, points smoothed like the drawn ink. Next option if it degrades: cloud OCR (needs approval). |
| Shape snapping: hold still 0.5 s; result is clean ink, not a shape object (user's choice) | Keeps brush look and partial eraser. Risk: a large letter held still can snap. |
| Dark mode: chrome plus dark paper; stored colours unchanged, near-black ink shown near-white; marker has no halo on dark paper | PDF stays light. Sticky notes keep their pastel paper. The marker halo read as a glow on dark. |
| Theme lives in `settings.json`, not `library.json` | Backups never carry preferences. |
| Title bar: app-drawn `TitleBar` via `window_manager` 0.7.2 (user's choice, 2026-12-19; replaces the DWM-tinted native bar) | Rail colour, centred title, native-style buttons, snap layouts on maximise. Same pinned package Marksource uses. Costs: `cnativeapi` C++ builds during `flutter build` (release build about 3 min the first time). `WindowCaption` (DWM tint) stays as the fallback if the window library fails. |
| Page card's menu is faint until hovered, never hidden | A finger cannot hover on the Spin 3. |
| Pen tuning (pressure curve, barrel button, prediction) saved in `settings.json` as `_pref` strings | One choice per pen, like the grid. Tool, colours and sizes still reset on start. |
| Library folder: copy (never move) into the chosen folder, then close the app; an existing library there opens as it is (user's choice, 2026-12-19) | A failed copy costs nothing; the index copies last so a cut-short copy is redone. Restart, not a live swap, because the open repository holds the old root. A missing folder falls back to `%APPDATA%` silently (Settings shows the path). Two devices open at once on OneDrive will conflict. |
| Grid style and palette side are app preferences in `settings.json`, not per page | One choice for every page, as the user picks paper once. Per-page grid would need a `PageCodec` version bump. |
| UI overhaul after Marksource's macOS look (user's request, 2026-12-19) | Tokens and theme ported from Marksource Paper (light) and Ink (dark, with macOS blue `#0A84FF`): rail sidebar a step darker, grey page with white hairline cards, grey selection wash instead of accent pills, big bold title plus count, Settings as grouped inset cards, Segoe UI Variable, no ripple, pages fade in (180 ms) instead of the Windows zoom, which painted over the title bar. Canvas paper unchanged. Checked through widget-test screenshots with real fonts (harness not kept in the repo), not yet in the real app. |
| Brand drawn from the user's own handwriting (2026-12-19) | The strokes come from the user's sketch page, smoothed and re-inked. Icon: the "W" in a broad-nib style over a yellow highlighter swipe on paper, in a rounded square (`windows/runner/resources/app_icon.ico` with PNG entries 16-256 px, `assets/icons/app_icon.png` for the title bar). Wordmark: a collage of every brush (nib ink, pencil ghost, crayon dance-step arrows, highlighter, yellow and pink swashes, splatter, 1-2-3 beat dots) on the canvas grid, centred on the word (`docs/assets/wordmark.png`); `docs/assets/waltzjotter.gif` draws it in for the README. The user rejected the misregistered blue "riso" copy (read as a glitch). Rendered by a throwaway Flutter-test harness with a hand-written GIF encoder (palette plus LZW); the harness was not kept. |
| Design critiques taken in part (three rounds, 2026-12-15) | Rejected: page boundary (infinite canvas), bundled Inter font (Segoe UI is native), shapes in the palette (stay in Insert), tldraw-style bottom toolbar (the palm covers it), dark paper `#1C1C1E` (equals black ink, would mismatch old dark thumbnails), accent `#5B9CF5` (too faint on white), an 8 px spacing sweep. Tried and reverted: white nib tips in dark mode (merged into the light body; would need a dark body too). |

## Pending approval (do not add without asking)

| Package | Purpose |
|---|---|
| Riverpod | State management (fallback: plain `ChangeNotifier`) |

## Open work

- [ ] User check in the app of the third critique: tool pill, active tool tint, S/M/L presets, "?" sheet, marker on dark paper, Clear dialog text.
- [ ] User check: grid menu (dots, squares, lines) in light and dark, Settings dialog rows, palette side remembered after restart.
- [ ] Lag on large pages (user report, 2026-12-19): asked whether it lags while writing, while panning and zooming, or on opening, and how much ink is on screen; no answer yet. Autosave is not the main cause (6,000 strokes: 37 ms and 7.8 MB per save, debug), but it costs about one frame a second while writing on a big page. Measure on the user's real page before changing anything.
- [ ] Rewrite the wordmark source: the sketch's middle letters overlap (reads "Walozjotter"); a clean pen-only "Waltzjotter" would re-render into the same collage. The render harness was not kept.
- [ ] User check: title bar (drag, double-click, snap layouts on maximise, buttons in light and dark).
- [ ] User check: brand palette (2026-12-19, after the Marksource look): warm paper, yellow main button, selected rows and notebook badge, blue focus. Tokens only, layout unchanged. Not yet seen in the real app.
- [ ] User check: the Marksource-style look in the real app, light and dark (library, Settings, canvas bars, menus, dialogs).
- [ ] User check: PDF of a large board (sheet count, size on paper, file size).
- [ ] User check: pen tuning kept after restart; ink on a sticky note moves, turns and deletes with it, and a tap still edits the note; Library folder to a test folder, then back to `%APPDATA%\Waltzjotter`.
- [ ] Spin 3 check of the prediction toggle and the path cache (pan a heavy page by hand).
- [ ] If lag remains: the 19 slow frames are neither build nor raster time; likely `toImageSync` GPU work. One 135 ms frame is probably first paint on page open (every visible stroke builds its outline and path).
- [ ] Memory cost of cached paths on the Spin 3 not measured. If tight, keep paths only near the view.

## Coming soon

- [ ] Sync: placeholder only. The library-folder setting is built, so OneDrive works one device at a time. A cloud backend needs ids, accounts and conflict merging.

## Known gaps

Built on purpose without these; pick them up when the user asks.

- Shapes have no fill; text and shapes cannot be recoloured after inserting. Only sticky notes recolour.
- Object rotation does not snap to angles.
- Ink on a sticky note moves with it only when its whole bounding box is on the note (no stored grouping; ink in a turned note's corners stays behind). A note with ink resizes uniformly, like any mixed selection.
- Touch cannot select or move objects.
- No page list inside the canvas; PDF export is one page at a time.
- Restore has no "replace my library" option.
- Search highlights nothing; no handwriting language picker.
- The shortcuts sheet lists the non-tool keys by hand; keep it in step with the bindings in `CanvasView`.

## Gotchas

Not covered in CLAUDE.md:

- Never judge ink latency in a debug build. Use the release or profile exe.
- OneNote draws ink outside the app's frame loop, so Flutter trails by a frame or two; prediction covers it. Don't retry the delegated ink trail without a way to sync to Flutter's presented frames.
- Profiling memory: `Get-Process waltzjotter` (PrivateMemorySize64). Task Manager's figure includes GPU driver pools. Empty page floor is about 146 MB working set.
- The auto camera writes its stats only after the full 20 s on an open page; closing early leaves the old file.
- `LNK1104` while an instance is running: the user's open copy locks the exe. Ask them to close it, or build `--profile` instead (separate output folder). Never kill their process.
- Single instance (2026-12-19): `windows/runner/main.cpp` holds the mutex `Local\Waltzjotter.SingleInstance`; a second launch finds the window by class plus the title "Waltzjotter" and brings it forward. Changing the window title breaks that lookup (the app still refuses to start twice). It also applies to `flutter run` while the release exe is open.
- The exe is `Waltzjotter.exe` (`BINARY_NAME`, 2026-12-19). Changing `BINARY_NAME` needs `build/windows/x64/CMakeCache.txt` deleted, or CMake fails with `No target "waltzjotter"` (the cache keeps the old install prefix).
- After an icon change Windows can keep the old icon in Explorer and pinned taskbar shortcuts (icon cache); unpin and pin again.
- Release builds now compile `cnativeapi` (window_manager's C++ core): about 3 minutes the first time.
- Screenshots without the real app: a widget test can load Windows fonts with `FontLoader` (`C:/Windows/Fonts/SegUIVar.ttf`, and `materialicons-regular.otf` from the Flutter cache for icons), pump the screen inside a `RepaintBoundary` and write `toImage` as PNG. Material elevation shadows render as hard dark outlines there; that is the test renderer, not the app.
- `TitleBar` sits in `MaterialApp.builder`, above the navigator: no `Overlay`, so no tooltips in it.
- The MSYS2 Python on this machine cannot build Pillow (no wheels); do not reach for it for image work.
- Scripted edits from bash: heredocs can eat backslashes, so `'\n'` in Dart has arrived as a real newline. Check files after scripted edits with escapes, or use the editor tool.
- Release crashes with `0xc0000005` in `flutter_windows.dll` (Event Viewer, Application log, ID 1000): symbolise the offset with `flutter_windows.dll.pdb` from `<flutter>/bin/cache/artifacts/engine/windows-x64-release/` via dbghelp. Early warning in debug: `Failed to update ui::AXTree ... will not be in the tree`. Only shows with Windows accessibility active.
- Canvas shortcuts died after zooming on the Spin 3 (not reproducible in tests), so `_takeFocus` reclaims focus on every press, scroll and pinch on the page, except while a canvas text box is edited.
- A "disconnect" during handwriting tests (2026-12-14) was explorer.exe restarting (Winlogon ID 1002), not the app. If it returns, test To text on mouse-drawn ink, and ask before enabling `LocalDumps` for explorer.exe.
- `FilledButton.styleFrom(backgroundColor: ...)` alone leaves the label in the theme's `onPrimary`, dark blue in dark mode. Set `foregroundColor` too.

## Session log

- **2026-12-11:** Pen spike, delegated ink trail (rejected), tools and palette, smooth outlines, step 1 camera with raster cache, step 2 pen engine (packed strokes, partial eraser, barrel button, lasso), step 3 document model and page codec, step 4 brushes and palette.
- **2026-12-12:** Fixed the release-only accessibility crash (merged OverlayPortal semantics). Committed step 4.
- **2026-12-14:** Steps 4b-8: ruler, plain-file library with autosave and PDF, canvas objects, backup and thumbnails, search, handwriting to text, shape snapping, dark mode, focus fix, sync placeholder, Settings dialog.
- **2026-12-15:** Library polish and dark previews. Predict pen tip toggle. Stroke path cache (frames over budget 27 -> 19, total p99 33.8 -> 21.8 ms on 5,000 synthetic strokes). Three design critiques: library polish, title bar tint, confirmed Clear, zoom menu, Saved label, letter-key tools, dot grid (user checked); then tool pill, active tool tint, S/M/L presets, "?" shortcuts sheet, dark chrome colours, no marker halo on dark, white text on red buttons (`43b70d0`, not yet checked by the user). Compacted this handoff twice. 177 tests pass, release build OK.
- **2026-12-16:** Grid styles (none, dots, squares, lines) from a top-bar menu; grid style and palette side saved in `settings.json` and editable in Settings (dialog now scrolls). Preferences share one `_pref` helper in `LibraryRepository`. 179 tests pass, release build OK.
- **2026-12-18/19:** Three commits, all pushed.
  - `ee603cc` (2026-12-18): the 2026-12-16 grid and palette-side work, plus HANDOFF moved to docs/ and README status pointing here.
  - `07f7486`: pen tuning (pressure curve, barrel button, prediction) saved in `settings.json`; pressing a sticky note also selects the ink wholly on it (`InkBuffer.withInkOn`); Settings > Library folder (copy, keep the old copy, close; `settings.json` stays in `%APPDATA%`); PDF export as A4 sheets at print size on a fixed grid from the page origin, empty sheets skipped, one sheet rendered at a time (multi-page `PdfWriter`); the same grid drawn on the canvas as a sheet guide, chosen in the grid menu (`sheets` pref).
  - `9ba9099`: UI overhaul after Marksource's macOS look: `AppChrome` tokens, `Radii`, `TextSize`, full component theme, `FloatingSurface` for canvas chrome, library restyle, Settings as grouped cards, pages fade in instead of zooming (the zoom painted over the title bar; the area under the bar is also clipped now).
  - Also in `9ba9099`: custom title bar via `window_manager` 0.7.2 (approved; pinned with `nativeapi`, `nativeapi_flutter`, `cnativeapi` 0.6.3). Runner window title is "Waltzjotter".
  - Also in `9ba9099`: brand from the user's handwriting: app icon, title bar mark, README GIF and wordmark.
  - Measured: autosave of 6,000 strokes, 37 ms and 7.8 MB per save (debug).
  - 184 tests pass, release build OK. None of it checked on the Spin 3 or by the user in the real app yet (see Open work).
- **2026-12-19 (later):** Brand palette from the wordmark (warm paper, highlighter yellow for the main button, selection, notebook badge and section folders; blue pen for focus). Exe renamed `Waltzjotter.exe`. Single instance. Portable zip `Waltzjotter-0.1.0-windows-x64.zip` as in Marksource. 184 tests pass, release build OK. The taskbar showing the Flutter logo is Windows' stale icon cache (the exe holds only the W).
