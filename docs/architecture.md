# Architecture

Follows the hybrid layout from Flutter's official architecture guide: UI organised by feature, data organised by type, plus a pure-Dart domain layer for the document model.

## Folders

| Path | Holds | May import |
|---|---|---|
| `lib/app/` | Root widget, routing, dependency setup | everything |
| `lib/core/` | Constants, extensions, logging, small utils | Dart SDK only |
| `lib/domain/models/` | Notebook, Section, Page, CanvasObject types | `core` |
| `lib/domain/commands/` | Undoable edit commands and the command stack | `domain`, `core` |
| `lib/domain/geometry/` | Spatial index, hit testing, stroke maths | `domain`, `core` |
| `lib/data/database/` | Drift tables, DAOs, migrations | `domain`, `core` |
| `lib/data/repositories/` | Single source of truth per aggregate | `data`, `domain`, `core` |
| `lib/data/services/` | Export/import, thumbnails, pen-input bridge | `data`, `domain`, `core` |
| `lib/ui/core/` | Shared widgets, theme tokens | Flutter, `core` |
| `lib/ui/<feature>/` | Views and view models for one feature | `ui/core`, `data`, `domain`, `core` |
| `lib/ui/dev/` | Throwaway diagnostics (pen spike) | anything; delete when done |
| `assets/shaders/` | Brush fragment shaders | |
| `test/` | Mirrors `lib/` one to one | |

## Rules

- Dependencies point inward: `ui` -> `data` -> `domain` -> `core`. `domain` never imports Flutter, so the document model and undo logic stay unit-testable.
- No widget rebuilds while drawing. Pointer handlers write to a mutable buffer and repaint through a `Listenable`.
- Package imports only (`package:waltzjotter/...`), enforced by `always_use_package_imports`.
- One public class per file, snake_case filenames.
- Every canvas edit is a command so undo/redo always works.

## Pen input notes

- Windows Ink reports pressure normalised to 0-1024, so the Acer Spin 3's 4096-level AES pen arrives as about 1024 levels. That is enough for natural strokes.
- Flutter reads Windows pen events via WM_POINTER (flutter#165323). The spike confirmed pressure, eraser end (`invertedStylus`) and pen hover (`stylus`) on the Spin 3, so we use the standard `PointerEvent` pipeline.
- No tilt or orientation on the AES 1.0 pen. Do not build features that depend on them.
- Palm rejection: ignore touch while the pen is hovering or down, plus about 500 ms after it leaves.
