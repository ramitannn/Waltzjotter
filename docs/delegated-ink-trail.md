# Delegated ink trail: research and integration plan

> **Outcome (2026-12-11): rejected.** Built as a native runner module (topmost DirectComposition target on the Flutter view HWND, time-based removal) and tested on the Acer Spin 3. The trail was laggy and visibly offset from the Flutter-drawn ink, and felt worse than prediction alone. All code was removed. Likely causes, if anyone revisits: a topmost DComp target on a blt-model swap-chain window is composed out of step with Flutter's present, and integer `ptPixelLocation` points plus fixed-time removal do not track Flutter's real frame timing. Do not retry without a way to sync removal to Flutter's presented frames.

Researched 2026-12-11 after the release-build pen spike was still noticeably behind OneNote.

## What it is

Windows 11 lets an app hand the newest few ink points straight to the DirectComposition compositor (DWM). DWM draws them as a "wet" trail joined to the end of the ink the app has already rendered, on the very next composition. This skips the app's own render and present, which is where Flutter loses one to two frames. The app still draws the real ("dry") stroke. As it catches up, it removes the trail points it has now drawn.

Chromium uses the same OS API for the web Ink API (`navigator.ink.requestPresenter()`). Chromium's engineers measured about 1.5 frames, around 24 ms, saved over their previous fastest path, with total latency under 20 ms when it works.

## The API (dcomp.h, Windows SDK 10.0.26100 on this machine)

```cpp
struct DCompositionInkTrailPoint { float x; float y; float radius; };

IDCompositionInkTrailDevice      // QueryInterface from the DComp device
  CreateDelegatedInkTrail(IDCompositionDelegatedInkTrail**)
  CreateDelegatedInkTrailForSwapChain(IUnknown* swapChain, IDCompositionDelegatedInkTrail**)

IDCompositionDelegatedInkTrail   // set as content of a DComp visual
  StartNewTrail(const D2D1_COLOR_F& color)
  AddTrailPoints(points, count, UINT* generationId)
  AddTrailPointsWithPrediction(points, count, predicted, predictedCount, UINT* generationId)
  RemoveTrailPoints(UINT generationId)
```

Points are in the visual's pixel space. `radius` is per point, so pressure-driven width is possible. The trail has one solid colour per stroke.

## How it fits Flutter on Windows

- Flutter's Windows embedder presents through a blt-model ANGLE swap chain on its view HWND, not DirectComposition. So `CreateDelegatedInkTrailForSwapChain` is not usable. We have no access to that swap chain, and it is not a composition swap chain anyway.
- Instead, our own DComp device creates a topmost target on the Flutter view HWND (`CreateTargetForHwnd(hwnd, TRUE)`). Its single visual holds the ink trail from `CreateDelegatedInkTrail`. Topmost DComp content composes above the window's redirected content, which is what Chromium does too (ink visual on top of everything).
- Points must be added as early as possible: in native code, when `WM_POINTERUPDATE` arrives for the pen, before Dart sees the event. We subclass the Flutter view HWND (`SetWindowSubclass`), feed the trail, then pass the message on to Flutter unchanged.
- Removal: Dart reports the last input point it has painted, and native code calls `RemoveTrailPoints` for that generation. Early removal leaves a brief gap; late removal leaves a brief overlap that is invisible for opaque ink.

## Limits and risks

| Risk | Impact | Mitigation |
|---|---|---|
| Wet trail is one solid colour with round joins | Pencil, crayon and highlighter textures appear only once Flutter repaints, one or two frames later | Fine for pens. For textured brushes the solid wet tail is short and quickly replaced; for highlighter use a lighter colour or disable the trail. |
| Coordinates must match Flutter's pixels | Trail offset from the real ink | Use physical client pixels on both sides; the canvas camera (pan, zoom) does not apply to wet ink because it is in screen space. |
| Trail must be clipped to the canvas | Ink drawn over the palette or toolbars | Set a clip on the visual to the canvas rect, updated from Dart on layout changes. |
| Topmost DComp target over a blt-model HWND is unverified with Flutter | Whole approach fails | Spike first (below) before any engine work. |
| Win32 docs are thin (prerelease notes) | Trial and error | Chromium source as reference implementation. |
| Windows 10 or older builds | No API | Feature-detect with `QueryInterface`; fall back to prediction-only. Not a concern for the Spin 3 (Windows 11, build 26200). |

## Spike plan (step 0b)

1. `windows/runner/ink_trail.{h,cpp}`: create a DComp device (`DCompositionCreateDevice3`), QI for `IDCompositionInkTrailDevice`, topmost target on the Flutter view HWND, one visual with the trail as content, commit.
2. Subclass the view HWND: on pen `WM_POINTERDOWN` call `StartNewTrail(black)`; on `WM_POINTERUPDATE` read `GetPointerPenInfoHistory` (all coalesced samples) and add them with radius from pressure; on `WM_POINTERUP` clear.
3. Removal for the spike: native, time-based (drop generations older than about 40 ms). Replace with Dart-driven removal in the engine.
4. Compare side by side with OneNote and with the current spike (trail on or off via a method channel toggle).
5. Pass criteria: the trail sits on the pen tip, joins the Flutter-drawn stroke without visible gaps or offset, and does not draw outside the canvas.

## Sources

- IDCompositionDelegatedInkTrail: https://learn.microsoft.com/en-us/windows/win32/api/dcomp/nn-dcomp-idcompositiondelegatedinktrail
- IDCompositionInkTrailDevice: https://learn.microsoft.com/en-us/windows/win32/api/dcomp/nn-dcomp-idcompositioninktraildevice
- DelegatedInkTrailVisual (WinRT equivalent): https://learn.microsoft.com/en-us/uwp/api/windows.ui.composition.delegatedinktrailvisual
- Chromium graphics-dev thread "Delegated Ink Trails": https://groups.google.com/a/chromium.org/g/graphics-dev/c/cErEIr4NECg/m/qgidUJHvAwAJ
- Intent to Ship: Delegated Ink Trails: https://groups.google.com/a/chromium.org/g/blink-dev/c/ZtqwKR_HIAE/m/t61vWodBBQAJ
- Chromium tracking issue: https://issues.chromium.org/issues/40118757
- Flutter Windows swap chain (blt-model, no DComp): https://github.com/flutter/flutter/issues/197046
