# Waltzjotter

Flutter Windows app: Freeform-style infinite canvas pages inside OneNote-style notebooks. Target device: Acer Spin 3 (Wacom AES pen). Local-first, single user.

- Start every session by reading `HANDOFF.md`; update its checklists and session log before ending.
- Plan: `C:\Users\ralph\.claude\plans\hello-let-us-plan-serene-shamir.md`. Architecture and layer rules: `docs/architecture.md`.
- Flutter 3.50 ships Material as the `material_ui` package; import `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`.
- Check with `flutter analyze` (must be clean) and `flutter test` before calling work done.
- Performance matters: no rebuilds on pointer move, cache committed strokes, cull to viewport.
- Ask before adding any pub package. Candidates already proposed: Riverpod, Drift, window_manager, a perfect-freehand port.
